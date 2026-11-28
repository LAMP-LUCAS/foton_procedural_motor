# frozen_string_literal: true

# Teste direcionado e isolado da verificação de identidade (ADR-141 D3,
# SPEC-RULE-078 SR-ID-03..07). Não carrega o environment do Redmine: é
# executável com `ruby -Ilib test/unit/identity_verifier_test.rb`.
require 'minitest/autorun'
require_relative '../../lib/foton_procedural_motor/identity_verifier'

# Stubs mínimos para exercitar o concern sem carregar o environment do Redmine.
# O arquivo continua executável com `ruby -Ilib test/unit/identity_verifier_test.rb`.
unless defined?(ActiveSupport::Concern)
  module ActiveSupport
    module Concern; end
  end
end

unless 1.respond_to?(:minutes)
  class Numeric
    def minutes
      self * 60
    end
  end
end

unless nil.respond_to?(:present?)
  class Object
    def blank?
      respond_to?(:empty?) ? !!empty? : !self
    end

    def present?
      !blank?
    end
  end
end

class FakeIdentityNonceCache
  def initialize
    @store = {}
  end

  def write(key, value, unless_exist: false, expires_in: nil)
    return false if unless_exist && @store.key?(key)
    @store[key] = value
    true
  end
end

class FakeIdentityLogger
  def info(_message); nil; end
  def warn(_message); nil; end
end

unless defined?(::Rails)
  module ::Rails
    def self.cache
      @cache ||= FakeIdentityNonceCache.new
    end

    def self.cache=(cache)
      @cache = cache
    end

    def self.logger
      @logger ||= FakeIdentityLogger.new
    end
  end
end

class FakeIdentityUser
  attr_reader :id

  def initialize(id, active: true)
    @id = id
    @active = active
  end

  def active?
    @active
  end
end

unless defined?(::User)
  class ::User
    class << self
      attr_accessor :identity_stub

      def find_by_id(_id)
        identity_stub
      end

      def current
        nil
      end
    end
  end
end

unless FotonProceduralMotor.respond_to?(:identity_secret)
  module FotonProceduralMotor
    def self.identity_secret
      IdentityVerifierTest::SECRET
    end
  end
end

require_relative '../../app/controllers/concerns/foton_procedural_motor/api_key_auth'

# Harness do concern: substitui apenas as colaborações de infraestrutura.
class IdentityConcernHarness
  include FotonProceduralMotor::ApiKeyAuth

  Request = Struct.new(:headers, :request_method, :path)

  attr_reader :request, :status, :error, :cache, :user

  def initialize(headers, method: 'PUT', path: '/motor/activities/17/progress',
                 user_active: true, cache: FakeIdentityNonceCache.new)
    # O concern lê headers HTTP completos; o helper de teste usa sufixos.
    http_headers = headers.each_with_object({}) do |(key, value), acc|
      acc["X-MundoAEC-#{key}"] = value
    end
    @request = Request.new(http_headers, method, path)
    @cache = cache
    @user = FakeIdentityUser.new(42, active: user_active)
    @status = nil
    @error = nil
    # Compatível com o concern antes e depois da extração dos seams.
    Rails.cache = @cache if Rails.respond_to?(:cache=)
    User.identity_stub = @user if User.respond_to?(:identity_stub=)
  end

  def authenticate
    send(:authenticate_api_key)
  end

  def render(json:, status:)
    @status = status
    @error = json[:error]
    false
  end

  private

  def identity_secret
    IdentityVerifierTest::SECRET
  end

  def identity_nonce_cache
    @cache
  end

  def find_identity_user(_id)
    @user
  end

  def log_identity_accepted(_identity, _user)
    nil
  end
end

class IdentityVerifierTest < Minitest::Test
  SECRET = 'segredo-de-teste-p5'
  NOW = 1_764_000_000

  # O payload assinado pelo Kong `maec-identity` é
  # client|key|user|issued|nonce|escopos, onde `escopos` é EXATAMENTE o valor
  # do header X-MundoAEC-Scopes (canônico: ordenado e unido por ',' no Kong;
  # string vazia na rota de onboarding require_link=false). O Redmine não
  # reordena: qualquer alteração no header invalida a assinatura.
  def headers(user: '42', issued: NOW.to_s, nonce: 'abc123', secret: SECRET, client: 'client-1',
              key: 'key-1', scopes: 'issues:read,drafts:write')
    payload = [client, key, user, issued, nonce, scopes].join('|')
    signature = OpenSSL::HMAC.hexdigest('SHA256', secret, payload)
    {
      'Client-Id' => client,
      'Key-Id' => key,
      'Redmine-User-Id' => user,
      'Issued-At' => issued,
      'Nonce' => nonce,
      'Signature' => signature,
      'Scopes' => scopes,
      'Verified' => '1'
    }
  end

  def verify(h, **opts)
    FotonProceduralMotor::IdentityVerifier.verify(h, secret: opts.fetch(:secret, SECRET), now: NOW)
  end

  # O concern valida com `Time.now`; os testes dele precisam de issued atual.
  def headers_agora(**opts)
    headers(**opts, issued: Time.now.to_i.to_s)
  end

  def test_assinatura_valida_e_positiva
    identity = verify(headers)
    refute_nil identity
    assert_equal 42, identity[:redmine_user_id]
    assert_equal 'client-1', identity[:client_id]
    assert_equal %w[issues:read drafts:write], identity[:escopos]
  end

  # ── GR-04: escopos dentro do HMAC (opção A) ─────────────────────────────
  # O valor canônico vem do Kong (table.sort + ","); aqui o Redmine usa o valor
  # recebido no header, sem reordenar. Qualquer troca/remoção/adição de escopo
  # no header sem reassinar deve derrubar a verificação (fail-closed).

  def test_escopos_assinados_corretos_sao_aceitos
    identity = verify(headers(scopes: 'drafts:write,issues:read,progress:write'))
    refute_nil identity
    assert_equal %w[drafts:write issues:read progress:write], identity[:escopos]
  end

  def test_troca_de_escopo_no_header_sem_reassinar_e_rejeitada
    h = headers(scopes: 'drafts:write,issues:read')
    h['Scopes'] = 'drafts:write,progress:write'
    assert_nil verify(h), 'trocar escopo sem reassinar deve falhar'
  end

  def test_remocao_do_header_de_escopos_e_rejeitada
    h = headers(scopes: 'drafts:write,issues:read')
    h.delete('Scopes')
    assert_nil verify(h), 'remover escopo assinado deve falhar'
  end

  def test_adicao_de_escopo_no_header_e_rejeitada
    h = headers(scopes: 'drafts:write')
    h['Scopes'] = 'drafts:write,issues:read'
    assert_nil verify(h), 'adicionar escopo sem reassinar deve falhar'
  end

  def test_ordem_dos_escopos_alterada_e_rejeitada
    h = headers(scopes: 'drafts:write,issues:read')
    h['Scopes'] = 'issues:read,drafts:write'
    assert_nil verify(h), 'a ordem canônica é parte do payload assinado'
  end

  def test_escopos_vazios_assinados_sao_aceitos_no_onboarding
    identity = verify(headers(scopes: ''))
    refute_nil identity, 'require_link=false pode não ter escopos'
    assert_equal [], identity[:escopos]
    assert_nil verify(headers(scopes: 'issues:read').merge('Scopes' => ''))
  end

  def test_escopo_adulterado_no_concern_e_401
    h = headers_agora(scopes: 'drafts:write,issues:read')
    h['Scopes'] = 'drafts:write,issues:read,progress:write'
    harness = IdentityConcernHarness.new(h)
    assert_equal false, harness.authenticate
    assert_equal :unauthorized, harness.status
    assert_equal 'Invalid MundoAEC identity', harness.error
  end

  def test_impersonacao_troca_do_usuario_e_rejeitada
    h = headers
    h['Redmine-User-Id'] = '99'
    assert_nil verify(h), 'trocar o usuário sem reassinar deve falhar'
  end

  def test_impersonacao_com_verified_forjado_e_rejeitada
    h = headers
    h['Verified'] = '1'
    h['Signature'] = '0' * 64
    assert_nil verify(h)
  end

  def test_assinatura_com_outro_segredo_e_rejeitada
    assert_nil verify(headers(secret: 'outro-segredo'))
  end

  def test_issued_fora_da_janela_e_rejeitado
    assert_nil verify(headers(issued: (NOW - 301).to_s))
    assert_nil verify(headers(issued: (NOW + 301).to_s))
  end

  def test_issued_no_limite_da_janela_e_aceito
    refute_nil verify(headers(issued: (NOW - 300).to_s))
  end

  def test_sem_nonce_ou_usuario_invalido_e_rejeitado
    h = headers
    h.delete('Nonce')
    assert_nil verify(h)
    assert_nil verify(headers(user: '0'))
    assert_nil verify(headers(user: 'admin'))
  end

  def test_sem_segredo_fail_closed
    assert_nil verify(headers, secret: '')
  end

  def test_headers_sao_lidos_do_request
    request = Struct.new(:headers).new({
      'HTTP_X_MUNDOAEC_CLIENT_ID' => 'c',
      'X-MundoAEC-Client-Id' => 'client-1',
      'X-MundoAEC-Key-Id' => 'key-1'
    })
    lidos = FotonProceduralMotor::IdentityVerifier.headers_from(request)
    assert_equal 'client-1', lidos['Client-Id']
    assert_equal 'key-1', lidos['Key-Id']
  end

  # ── SR-ID-07: progress:write é um escopo separado (ADR-141 D4) ──────────

  def test_operacao_de_progresso_exige_progress_write
    verifier = FotonProceduralMotor::IdentityVerifier
    assert_equal 'progress:write', verifier.scope_exigido(
      metodo: 'PUT', path: '/motor/activities/17/progress'
    )
    assert_equal 'progress:write', verifier.scope_exigido(
      metodo: 'PUT', path: '/motor/activities/17/progress/?campo=1'
    )
    assert_equal 'progress:write', verifier.scope_exigido(
      metodo: 'PATCH', path: '/motor/activities/17/progress'
    )
  end

  def test_outras_operacoes_mantem_escopo_explicito
    verifier = FotonProceduralMotor::IdentityVerifier
    assert_equal 'drafts:write', verifier.scope_exigido(metodo: 'POST', path: '/motor/drafts')
    assert_equal 'drafts:write', verifier.scope_exigido(metodo: 'PUT', path: '/motor/activities/17')
    assert_equal 'issues:read', verifier.scope_exigido(metodo: 'GET', path: '/motor/activities/17/progress')
  end

  def test_metodo_nao_mapeado_e_fail_closed
    assert_nil FotonProceduralMotor::IdentityVerifier.scope_exigido(
      metodo: 'TRACE', path: '/motor/dashboard'
    )
  end

  def test_progress_com_drafts_write_so_e_403
    h = headers_agora(scopes: 'drafts:write')
    harness = IdentityConcernHarness.new(h)
    assert_equal false, harness.authenticate
    assert_equal :forbidden, harness.status
    assert_equal 'MundoAEC identity scope insufficient', harness.error
  end

  def test_progress_com_progress_write_e_autorizado
    h = headers_agora(scopes: 'progress:write')
    harness = IdentityConcernHarness.new(h)
    assert_equal true, harness.authenticate
    assert_nil harness.status
    assert_equal 42, harness.send(:current_api_user).id
  end

  def test_metodo_nao_mapeado_no_concern_e_403
    harness = IdentityConcernHarness.new(headers_agora, method: 'TRACE', path: '/motor/dashboard')
    assert_equal false, harness.authenticate
    assert_equal :forbidden, harness.status
  end

  # ── SR-ID-03/04/06/07: barreiras do tier 1 ──────────────────────────────

  def test_replay_do_mesmo_nonce_na_segunda_chamada_e_401
    assinado = headers_agora(scopes: 'issues:read,drafts:write,progress:write')
    primeira = IdentityConcernHarness.new(assinado)
    assert_equal true, primeira.authenticate
    assert_nil primeira.status

    segunda = IdentityConcernHarness.new(assinado, cache: primeira.cache)
    assert_equal false, segunda.authenticate
    assert_equal :unauthorized, segunda.status
    assert_equal 'MundoAEC identity replay detected', segunda.error
  end

  def test_usuario_inativo_e_401
    assinado = headers_agora(scopes: 'issues:read,drafts:write,progress:write')
    harness = IdentityConcernHarness.new(assinado, user_active: false)
    assert_equal false, harness.authenticate
    assert_equal :unauthorized, harness.status
    assert_equal 'MundoAEC identity user inactive', harness.error
  end

  def test_escopo_insuficiente_em_leitura_e_403
    h = headers_agora(scopes: 'drafts:write')
    harness = IdentityConcernHarness.new(h, method: 'GET', path: '/motor/dashboard')
    assert_equal false, harness.authenticate
    assert_equal :forbidden, harness.status
    assert_equal 'MundoAEC identity scope insufficient', harness.error
  end

  def test_assinatura_ausente_e_401_sem_fallback_para_outros_tiers
    h = headers_agora
    h.delete('Signature')
    harness = IdentityConcernHarness.new(h)
    assert_equal false, harness.authenticate
    assert_equal :unauthorized, harness.status
    assert_equal 'Invalid MundoAEC identity', harness.error
  end
end
