# frozen_string_literal: true

require 'openssl'

module FotonProceduralMotor
  # ADR-141 D3 / SPEC-RULE-078 SR-ID-03..07.
  #
  # Verificação PURA dos headers assinados pelo plugin Kong `maec-identity`.
  # Nenhuma dependência de Rails: é testável isoladamente e não confia em
  # nenhum header não assinado (inclusive `X-MundoAEC-Verified: 1` forjado).
  #
  # Payload: client|key|user|issued|nonce|escopos — HMAC-SHA256 em hex.
  # `escopos` é exatamente o valor recebido em X-MundoAEC-Scopes (o Kong
  # canonicaliza com table.sort + ',' antes de assinar; rota de onboarding
  # require_link=false envia string vazia). Aqui NÃO reordenamos: adulterar,
  # remover, adicionar ou reordenar escopos quebra a assinatura (GR-04/A).
  module IdentityVerifier
    WINDOW_SECONDS = 300
    PREFIX = 'X-MundoAEC-'
    SUFFIXES = %w[Client-Id Key-Id Redmine-User-Id Issued-At Nonce Signature Scopes Verified].freeze
    OBRIGATORIOS = %w[Client-Id Key-Id Redmine-User-Id Issued-At Nonce Signature].freeze

    # SR-ID-07 / ADR-141 D4: cada operação tem escopo explícito. `progress` é
    # escrita de execução de campo, distinta de rascunho/aprovação.
    SCOPO_LEITURA = 'issues:read'
    SCOPO_RASCUNHO = 'drafts:write'
    SCOPO_PROGRESSO = 'progress:write'
    METODOS_LEITURA = %w[GET HEAD OPTIONS].freeze
    METODOS_ESCRITA = %w[POST PUT PATCH DELETE].freeze
    # `/motor/activities/:id/progress`, com barra final ou query string.
    CAMINHO_PROGRESSO = %r{/activities/[^/]+/progress/?\z}i.freeze

    module_function

    def headers_from(request)
      SUFFIXES.each_with_object({}) do |suffix, acc|
        value = request.headers["#{PREFIX}#{suffix}"]
        acc[suffix] = value unless value.nil?
      end
    end

    # Devolve os dados resolvidos ou nil (fail-closed). Nunca lança para o
    # chamador com dado inválido: o concern transforma nil em 401.
    def verify(headers, secret:, now: Time.now.to_i, window_seconds: WINDOW_SECONDS)
      return nil if blank?(secret)
      return nil unless headers.is_a?(Hash)
      return nil unless OBRIGATORIOS.all? { |key| !blank?(headers[key]) }

      user = headers['Redmine-User-Id'].to_s
      return nil unless user.match?(/\A[1-9]\d*\z/)

      issued = begin
        Integer(headers['Issued-At'].to_s, 10)
      rescue ArgumentError, TypeError
        nil
      end
      return nil if issued.nil?
      return nil if (now - issued).abs > window_seconds

      payload = [
        headers['Client-Id'].to_s,
        headers['Key-Id'].to_s,
        user,
        headers['Issued-At'].to_s,
        headers['Nonce'].to_s,
        headers['Scopes'].to_s
      ].join('|')
      expected = OpenSSL::HMAC.hexdigest('SHA256', secret.to_s, payload)
      return nil unless secure_compare(expected, headers['Signature'].to_s)

      {
        client_id: headers['Client-Id'].to_s,
        key_id: headers['Key-Id'].to_s,
        redmine_user_id: user.to_i,
        issued_at: issued,
        nonce: headers['Nonce'].to_s,
        escopos: headers['Scopes'].to_s.split(',').map(&:strip).reject(&:empty?)
      }
    end

    # Mapeamento puro operação → escopo (SR-ID-07). Método não reconhecido
    # devolve nil: o concern traduz isso em 403, nunca em acesso implícito.
    def scope_exigido(metodo:, path:)
      metodo = metodo.to_s.upcase
      return SCOPO_LEITURA if METODOS_LEITURA.include?(metodo)
      return nil unless METODOS_ESCRITA.include?(metodo)

      caminho = path.to_s.split(/[?#]/, 2).first.to_s
      return SCOPO_PROGRESSO if CAMINHO_PROGRESSO.match?(caminho)

      SCOPO_RASCUNHO
    end

    # Comparação em tempo constante: tamanhos diferentes também custam o
    # mesmo que uma comparação completa do tamanho esperado.
    def secure_compare(expected, received)
      a = expected.to_s.bytes
      b = received.to_s.bytes
      diff = a.size ^ b.size
      max = [a.size, b.size].max
      max.times do |i|
        diff |= (a[i] || 0) ^ (b[i] || 0)
      end
      diff.zero?
    end

    def blank?(value)
      value.nil? || value.to_s.empty?
    end
  end
end
