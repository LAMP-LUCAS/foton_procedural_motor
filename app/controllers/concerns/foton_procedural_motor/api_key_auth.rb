# frozen_string_literal: true

require 'digest'
require_relative '../../../../lib/foton_procedural_motor/identity_verifier'

module FotonProceduralMotor
  # Autenticação via API key para controllers motor.
  # Conforme D2.1 §5.1: autenticação obrigatória em todos os endpoints.
  #
  # Lógica de autenticação (3 tiers):
  #   1. Headers X-MundoAEC-* presentes → validar assinatura HMAC, janela,
  #      nonce, vínculo e usuário Redmine ativo (ADR-141 D3/D4). SEMPRE
  #      fail-closed: assinatura inválida NUNCA cai para os tiers abaixo.
  #   2. API key fornecida → validar contra User.find_by_api_key
  #   3. Sem key → verificar sessão Rails (User.current.logado? — UI interna)
  #   4. Nem identidade, key nem sessão → 401
  module ApiKeyAuth
    extend ActiveSupport::Concern

    FAILED_AUTH_LIMIT = 5
    LOCKOUT_DURATION = 15.minutes

    # SR-ID-07: escopo explícito por operação; nada é implícito.
    ESCOPO_LEITURA = 'issues:read'
    ESCOPO_ESCRITA = 'drafts:write'
    METODOS_LEITURA = %w[GET HEAD OPTIONS].freeze

    private

    def authenticate_api_key
      identity_headers = FotonProceduralMotor::IdentityVerifier.headers_from(request)
      return authenticate_mundoaec_identity(identity_headers) if identity_headers.any?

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

    # Tier 1 — identidade assinada pelo gateway. Qualquer header X-MundoAEC-*
    # sem assinatura válida é rejeitado aqui: nunca confiamos em header cru.
    def authenticate_mundoaec_identity(headers)
      secret = FotonProceduralMotor.identity_secret
      identity = FotonProceduralMotor::IdentityVerifier.verify(headers, secret: secret)
      return render_auth_error('Invalid MundoAEC identity') unless identity
      return render_auth_error('MundoAEC identity replay detected') unless register_identity_nonce!(identity[:nonce])

      user = User.find_by_id(identity[:redmine_user_id])
      return render_auth_error('MundoAEC identity user inactive') unless user && user.active?

      required_scope = METODOS_LEITURA.include?(request.request_method) ? ESCOPO_LEITURA : ESCOPO_ESCRITA
      unless identity[:escopos].include?(required_scope)
        return render_auth_error('MundoAEC identity scope insufficient', :forbidden)
      end

      @current_api_user = user
      Rails.logger.info("[Motor] Gateway identity accepted client=#{identity[:client_id]} user=#{user.id}")
      true
    end

    def render_auth_error(message, status = :unauthorized)
      render json: { error: message }, status: status
      false
    end

    # Nonce de uso único: protege contra replay dentro da janela temporal.
    # Falha de cache = fail-closed (não aceitamos o mesmo nonce duas vezes).
    def register_identity_nonce!(nonce)
      key = "motor:identity:nonce:#{Digest::SHA256.hexdigest(nonce)}"
      Rails.cache.write(
        key, 1,
        unless_exist: true,
        expires_in: FotonProceduralMotor::IdentityVerifier::WINDOW_SECONDS
      )
    rescue StandardError => e
      Rails.logger.warn("[Motor] Identity nonce cache unavailable: #{e.message}")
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
