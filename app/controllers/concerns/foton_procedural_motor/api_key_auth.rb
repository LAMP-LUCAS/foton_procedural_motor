# frozen_string_literal: true

module FotonProceduralMotor
  # Autenticação via API key para controllers motor.
  # Conforme D2.1 §5.1: autenticação obrigatória em todos os endpoints.
  #
  # Lógica de autenticação (3 tiers):
  #   1. API key fornecida → validar contra User.find_by_api_key
  #   2. Sem key → verificar sessão Rails (User.current.logado? — UI interna)
  #   3. Nem key nem sessão → 401
  module ApiKeyAuth
    extend ActiveSupport::Concern

    FAILED_AUTH_LIMIT = 5
    LOCKOUT_DURATION = 15.minutes

    private

    def authenticate_api_key
      api_key_value = request.headers['X-Redmine-API-Key']

      if api_key_value.present?
        if auth_rate_limited?(request.remote_ip)
          render json: { error: 'Too many failed attempts. Try again later.' }, status: :too_many_requests
          return false
        end

        user = User.find_by_api_key(api_key_value)
        if user.nil?
          track_auth_failure(request.remote_ip)
          render json: { error: 'Invalid API key' }, status: :unauthorized
          return false
        end

        clear_auth_failures(request.remote_ip)
        @current_api_user = user
        return true
      end

      if User.current.present? && User.current.logged?
        @current_api_user = User.current
        return true
      end

      render json: { error: 'API key or login required' }, status: :unauthorized
      false
    end

    def current_api_user
      @current_api_user
    end

    def auth_rate_limited?(ip)
      count = Rails.cache.read("motor:auth_failures:#{ip}") || 0
      count >= FAILED_AUTH_LIMIT
    end

    def track_auth_failure(ip)
      key = "motor:auth_failures:#{ip}"
      count = Rails.cache.increment(key, 1, expires_in: LOCKOUT_DURATION)
      Rails.logger.warn("[Motor] Auth failure #{count}/#{FAILED_AUTH_LIMIT} from #{ip}") if count >= FAILED_AUTH_LIMIT
    end

    def clear_auth_failures(ip)
      Rails.cache.delete("motor:auth_failures:#{ip}")
    end
  end
end
