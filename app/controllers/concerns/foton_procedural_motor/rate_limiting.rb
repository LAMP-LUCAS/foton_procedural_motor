# frozen_string_literal: true

module FotonProceduralMotor
  # Rate limiting concern para controllers motor.
  # Conforme D2.1 §5.1: 120 req/min + 2000 req/hour (Redis via Rails.cache).
  module RateLimiting
    extend ActiveSupport::Concern

    MINUTE_LIMIT = (ENV['FOTON_RATE_LIMIT_MINUTE'] || 120).to_i
    HOUR_LIMIT = (ENV['FOTON_RATE_LIMIT_HOUR'] || 2000).to_i

    private

    def check_rate_limit
      return true unless check_minute_limit && check_hour_limit

      true
    end

    def check_minute_limit
      user_key = current_api_user&.id || request.remote_ip
      key = "motor:rate:#{user_key}:#{minute_window}"
      count = Rails.cache.increment(key, 1, expires_in: 1.minute)

      if count > MINUTE_LIMIT
        set_rate_headers(MINUTE_LIMIT, 0, Time.now + 1.minute)
        response.headers['Retry-After'] = '60'
        render json: { error: 'Rate limit exceeded (per minute)' }, status: :too_many_requests
        return false
      end

      set_rate_headers(MINUTE_LIMIT, MINUTE_LIMIT - count, Time.now + 1.minute)
      true
    end

    def check_hour_limit
      user_key = current_api_user&.id || request.remote_ip
      key = "motor:rate:#{user_key}:#{hour_window}"
      count = Rails.cache.increment(key, 1, expires_in: 1.hour)

      if count > HOUR_LIMIT
        set_rate_headers(HOUR_LIMIT, 0, Time.now + 1.hour)
        response.headers['Retry-After'] = '3600'
        render json: { error: 'Rate limit exceeded (per hour)' }, status: :too_many_requests
        return false
      end

      true
    end

    def set_rate_headers(limit, remaining, reset_at)
      response.headers['X-RateLimit-Limit'] = limit.to_s
      response.headers['X-RateLimit-Remaining'] = remaining.to_s
      response.headers['X-RateLimit-Reset'] = reset_at.to_i.to_s
    end

    def minute_window
      (Time.now.to_i / 60).to_s
    end

    def hour_window
      (Time.now.to_i / 3600).to_s
    end
  end
end
