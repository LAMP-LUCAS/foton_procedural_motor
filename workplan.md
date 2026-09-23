# Workplan — foton_procedural_motor

> Sprint planning para o plugin procedural motor do Foton.

---

## Fase 1: Fundação

> Custom Fields + Workflows + Plugin skeleton

- [ ] Criar estrutura do plugin (`init.rb`, `config/routes.rb`)
- [ ] Definir 8 trackers (Atividade, Cenário, Cotação, Contrato, Diário de Obra, RFI, Change Order, Inspeção)
- [ ] Criar migration `001_create_custom_fields` (~20 campos)
- [ ] Criar migration `002_create_trackers`
- [ ] Criar migration `003_create_issue_relations_types`
- [ ] Criar migration `004_create_issue_statuses`
- [ ] Criar migration `005_create_workflows` — transições por tracker
- [ ] Criar migration `006_create_issue_categories`
- [ ] Criar migration `007_create_roles_permissions`
- [ ] Criar migration `008_seed_data` — dados iniciais
- [ ] Implementar `IssuePatch` com `before_save` para Gates Engine
- [ ] Configurar menu item no Redmine
- [ ] Testes unitários dos custom fields
- [ ] Testes unitários dos workflows

---

## Fase 2: API Bridge

> Endpoints REST + Webhooks

- [ ] Implementar `MotorController` base com autenticação `X-Redmine-API-Key`
- [ ] `GET /activities/:id` — busca de atividade
- [ ] `POST /activities` — criação de atividade
- [ ] `PUT /activities/:id/progress` — atualização de progresso
- [ ] `GET /activities/:id/issues` — listagem de issues filhas
- [ ] `POST /drafts` — criação de draft (HITL)
- [ ] `PUT /drafts/:id/approve` — aprovação de draft
- [ ] `GET /scenarios` — listagem de cenários
- [ ] `POST /scenarios` — criação de cenário
- [ ] Implementar webhook emitter (`issue_created`, `issue_updated`, `time_entry_created`)
- [ ] Implementar assinatura HMAC nos webhooks
- [ ] Implementar retry policy + Dead Letter Queue
- [ ] Implementar rate limiting (120 req/min)
- [ ] Testes de integração da API Bridge
- [ ] Testes de webhook (assinatura, retry)

---

## Fase 3: Gates Engine

> Validação G1–G6

- [ ] `GateG1Precedencia` — precedência WBS
- [ ] `GateG2OrcamentoMinimo` — orçamento mínimo
- [ ] `GateG3LimiteCenario` — limite de cenário
- [ ] `GateG4PPCMinimo` — PPC mínimo (80%)
- [ ] `GateG5ChangeOrderLimit` — limite de CO (15%)
- [ ] `GateG6ProtecaoINCC` — proteção INCC (warning)
- [ ] Implementar `GateCache` com invalidação
- [ ] Implementar lazy evaluation dos gates
- [ ] Implementar batch queries para G4/G5
- [ ] Logging estruturado (Journal + arquivo)
- [ ] Template de mensagens de erro padronizado
- [ ] Testes unitários de cada gate
- [ ] Testes de integração (gates + API)

---

## Fase 4: Dashboard Integration

> MundoAEC ↔ Foton sync

- [ ] Configurar webhooks Foton → MundoAEC
- [ ] Configurar endpoints MundoAEC → Foton
- [ ] Sincronização de estado tri-dimensional
- [ ] Sincronização de custos e progresso
- [ ] Dashboard consolidado no MundoAEC
- [ ] Tratamento de conflitos de concorrência
- [ ] Logs de sincronização
- [ ] Testes de integração end-to-end

---

## Fase 5: Harness Agêntico

> LLM parsing + Draft + HITL

- [ ] Integrar com Ollama/LiteLLM para parsing de dados brutos
- [ ] Implementar `LLMParser` para extração de campos
- [ ] Gerar drafts automaticamente a partir de inputs do MundoAEC
- [ ] Implementar fluxo de aprovação HITL (draft → approve → issue)
- [ ] Score de confiança do LLM
- [ ] Fallback para input manual quando confiança < threshold
- [ ] Testes de parsing com dados reais
- [ ] Testes do fluxo completo (input → LLM → draft → approve)

---

## Fase 1.5: Remediação (Auditoria 2026-09-13)

> Correção de bugs, melhorias e preenchimento de gaps identificados na auditoria.
> Guia completo: `docs/D3.1_Remediation_Guide.md`

### Bugs Críticos

- [ ] **B1** — Autenticação: Criar `Motor::BaseController` com `ApiKeyAuth` + `RateLimiting`; herdar em todos controllers motor
- [ ] **B2** — Draft ID: Simplificar `draft_id` para `"d-#{issue.id}"`; corrigir `find_draft`
- [ ] **B3** — GateCache: Remover `invalidate` (TTL expira naturalmente); remover `Rails.cache.keys`
- [ ] **B4** — IssuePatch: Adicionar `:create` ao `after_commit`; ajustar condição para `created? || pm_state_previously_changed?`
- [ ] **B5** — WebhookEmitter: Reduzir backoff para `[0, 1, 3, 5]` (máx 9s)
- [ ] **B6** — IssuesController: Trocar `find_or_create_by!` por `find_by` em `find_issue`
- [ ] **B7** — ScenariosController: Trocar `update_all` por `find_each { |s| s.update! }`

### Melhorias de Código

- [ ] **Q1** — Extrair `assign_custom_fields` para `CustomFieldAssignment` concern
- [ ] **Q2** — Extrair `find_contract` para `BaseGate` (protected)
- [ ] **Q3** — Corrigir N+1 queries em G3, G4, G5 (usar SQL joins em vez de Ruby select)
- [ ] **Q4** — Logger: Usar `Rails.logger` ou manter file handle aberto com flush

### Gaps de Testes

- [ ] **T1** — `test/unit/concerns/rate_limiting_test.rb` — Rate limit headers, 429
- [ ] **T2** — `test/unit/concerns/api_key_auth_test.rb` — Key válida/inválida/ausente
- [ ] **T3** — `test/unit/webhook_emitter_test.rb` — HMAC, retry, DLQ
- [ ] **T4** — `test/unit/gates/gate_cache_test.rb` — Cache hit/miss, TTL, reset
- [ ] **T5** — `test/unit/logger_test.rb` — Níveis, formatação
- [ ] **T6** — `test/unit/issue_patch_test.rb` — after_commit em create/update

### Documentação

- [ ] **D1** — Criar `CHANGELOG.md` (v0.1.0 → v0.2.0)
- [ ] **D2** — Atualizar `workplan.md` (este arquivo)

---

## Backlog

- [ ] Relatórios de desempenho (curva S, PPC chart)
- [ ] Notificações automáticas (WhatsApp/Telegram) para gates
- [ ] Exportação para Excel/PDF
- [ ] Integração com ESHome (sensores IoT em campo)
- [ ] Dashboard mobile responsivo
- [ ] Multi-idioma (PT-BR, EN, ES)
- [ ] Auditoria avançada (log de cada campo alterado)
- [ ] Rate limiting por projeto
- [ ] Cache Redis para queries pesadas
- [ ] Migração de dados do MundoAEC legado
