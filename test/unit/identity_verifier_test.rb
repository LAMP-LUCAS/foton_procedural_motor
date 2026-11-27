# frozen_string_literal: true

# Teste direcionado e isolado da verificação de identidade (ADR-141 D3,
# SPEC-RULE-078 SR-ID-03..07). Não carrega o environment do Redmine: é
# executável com `ruby -Ilib test/unit/identity_verifier_test.rb`.
require 'minitest/autorun'
require_relative '../../lib/foton_procedural_motor/identity_verifier'

class IdentityVerifierTest < Minitest::Test
  SECRET = 'segredo-de-teste-p5'
  NOW = 1_764_000_000

  def headers(user: '42', issued: NOW.to_s, nonce: 'abc123', secret: SECRET, client: 'client-1', key: 'key-1')
    payload = [client, key, user, issued, nonce].join('|')
    signature = OpenSSL::HMAC.hexdigest('SHA256', secret, payload)
    {
      'Client-Id' => client,
      'Key-Id' => key,
      'Redmine-User-Id' => user,
      'Issued-At' => issued,
      'Nonce' => nonce,
      'Signature' => signature,
      'Scopes' => 'issues:read,drafts:write',
      'Verified' => '1'
    }
  end

  def verify(h, **opts)
    FotonProceduralMotor::IdentityVerifier.verify(h, secret: opts.fetch(:secret, SECRET), now: NOW)
  end

  def test_assinatura_valida_e_positiva
    identity = verify(headers)
    refute_nil identity
    assert_equal 42, identity[:redmine_user_id]
    assert_equal 'client-1', identity[:client_id]
    assert_equal %w[issues:read drafts:write], identity[:escopos]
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
end
