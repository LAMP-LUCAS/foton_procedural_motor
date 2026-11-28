# frozen_string_literal: true

# GR-04 (opção A) — verificador cross-language do contrato de escopos.
#
# Lê da STDIN as linhas `HEADER:X-MundoAEC-<sufixo>=<valor>` emitidas pelo
# harness Lua de `kong/plugins/maec-identity` (que roda o handler REAL com
# PDK stubado e HMAC real do OpenResty). Usa o verificador REAL do plugin —
# nenhuma assinatura é recriada em Python/Ruby.
#
#   EXPECT=accept ruby test/cross_language/verify_maec_headers.rb < headers.txt
#
# `MAEC_CROSS_TEST_SECRET` é apenas um valor de teste, nunca o segredo de
# produção; ele não é impresso. Sem ele, usa o mesmo valor do harness Lua.

require_relative '../../lib/foton_procedural_motor/identity_verifier'

secret = ENV.fetch('MAEC_CROSS_TEST_SECRET', 'segredo-de-teste-f2b')
expected = ENV.fetch('EXPECT', 'accept')

headers = {}
$stdin.each_line do |line|
  next unless line.start_with?('HEADER:')

  nome, valor = line.chomp.split('=', 2)
  headers[nome.delete_prefix('HEADER:X-MundoAEC-')] = valor.to_s
end

issued = Integer(headers.fetch('Issued-At'))
identity = FotonProceduralMotor::IdentityVerifier.verify(headers, secret: secret, now: issued)
result = identity ? 'accept' : 'reject'
escopos = identity ? identity[:escopos].join(',') : '-'
puts "CROSS:result=#{result} escopos=#{escopos} headers=#{headers.size}"

abort("CROSS_FAIL: esperado #{expected}, obtido #{result}") unless result == expected
