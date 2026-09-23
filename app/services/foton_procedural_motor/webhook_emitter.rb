# frozen_string_literal: true

require 'httparty'

module FotonProceduralMotor
  class WebhookEmitter
    RETRY_BACKOFF = [0, 1, 3, 5].freeze # seconds (max 9s total)
    MAX_ATTEMPTS = 5
    REQUEST_TIMEOUT = { connect: (ENV['FOTON_WEBHOOK_CONNECT_TIMEOUT'] || 5).to_i,
                        read: (ENV['FOTON_WEBHOOK_READ_TIMEOUT'] || 10).to_i }.freeze

    def self.emit!(event:, issue:, data: {})
      metadata = FotonProceduralMotor::IssueMetadata.find_by(issue_id: issue.id)
      payload = {
        event: event,
        issue_id: issue.id,
        issue_subject: issue.subject,
        tracker: issue.tracker&.name,
        status: issue.status&.name,
        metadata: metadata&.as_json,
        timestamp: Time.current.iso8601
      }.merge(data)

      url = FotonProceduralMotor.settings['mundoaec_webhook_url']
      return log_skip(event, url) if url.blank?

      return unless valid_webhook_url?(url)

      secret = FotonProceduralMotor.webhook_secret
      hmac = secret.present? ? OpenSSL::HMAC.hexdigest('SHA256', secret, payload.to_json) : nil

      headers = { 'Content-Type' => 'application/json' }
      headers['X-Foton-Signature'] = hmac if hmac

      Thread.new do
        send_with_retry(event: event, issue: issue, payload: payload, headers: headers, url: url)
      end

      true
    end

    private_class_method

    def self.send_with_retry(event:, issue:, payload:, headers:, url:)
      last_error = nil

      MAX_ATTEMPTS.times do |attempt|
        begin
          response = HTTParty.post(
            url,
            body: payload.to_json,
            headers: headers,
            timeout: REQUEST_TIMEOUT
          )

          if response.success?
            AuditLog.log!(
              event: "webhook.#{event}",
              issue: issue,
              data: { status: response.code, url: url, attempt: attempt + 1 }
            )
            return response
          end

          last_error = "HTTP #{response.code}"
        rescue StandardError => e
          last_error = e.message
        end

        sleep(RETRY_BACKOFF[attempt] || RETRY_BACKOFF.last) if attempt < MAX_ATTEMPTS - 1
      end

      enqueue_dlq(
        event: event,
        issue_id: issue.id,
        payload: payload,
        error: last_error,
        url: url
      )

      AuditLog.log!(
        event: "webhook.#{event}.failed",
        issue: issue,
        data: { error: last_error, url: url, attempts: MAX_ATTEMPTS }
      )
    end

    BLOCKED_RANGES = [
      IPAddr.new('10.0.0.0/8'),
      IPAddr.new('172.16.0.0/12'),
      IPAddr.new('192.168.0.0/16'),
      IPAddr.new('169.254.0.0/16'),
      IPAddr.new('127.0.0.0/8')
    ].freeze

    def self.valid_webhook_url?(url)
      uri = URI.parse(url)
      return false unless uri.is_a?(URI::HTTP) || uri.is_a?(URI::HTTPS)

      host = uri.hostname
      return false if host.nil?

      ip = IPAddr.new(host) rescue nil
      if ip
        BLOCKED_RANGES.each do |range|
          return false if range.include?(ip)
        end
      end

      true
    rescue URI::InvalidURIError
      false
    end

    def self.log_skip(event, url)
      AuditLog.log!(
        event: "webhook.#{event}.skipped",
        data: { reason: 'no_webhook_url', url: url }
      )
    end

    def self.enqueue_dlq(event:, issue_id:, payload:, error:, url:)
      WebhookDlq.create!(
        event: event,
        issue_id: issue_id,
        payload: payload.to_json,
        error_message: error,
        target_url: url
      )
    rescue StandardError => e
      Rails.logger.error("[Motor] DLQ write failed: #{e.message}")
    end
  end
end
