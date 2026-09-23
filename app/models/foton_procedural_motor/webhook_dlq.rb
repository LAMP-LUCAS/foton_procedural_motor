# frozen_string_literal: true

module FotonProceduralMotor
  # Modelo para Dead Letter Queue de webhooks.
  # Armazena webhooks que falharam permanentemente após MAX_ATTEMPTS tentativas.
  class WebhookDlq < ApplicationRecord
    self.table_name = 'motor_webhook_dlqs'

    validates :event, presence: true
    validates :error_message, presence: true
    validates :target_url, presence: true

    scope :recent, -> { order(created_at: :desc).limit(100) }
    scope :by_event, ->(event) { where(event: event) }
    scope :pending, -> { where(processed: false) }

    def self.enqueue!(event:, issue_id:, payload:, error_message:, target_url:)
      create!(
        event: event,
        issue_id: issue_id,
        payload: payload.is_a?(String) ? payload : payload.to_json,
        error_message: error_message,
        target_url: target_url,
        processed: false
      )
    end

    def mark_processed!
      update!(processed: true, processed_at: Time.current)
    end

    def retryable?
      !processed? && (created_at > 24.hours.ago)
    end

    def self.cleanup_old!
      where('created_at < ?', 30.days.ago).delete_all
      where(processed: true).where('processed_at < ?', 24.hours.ago).delete_all
    end
  end
end
