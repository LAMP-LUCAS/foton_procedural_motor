# foton_procedural_motor

> Plugin Redmine para motor procedural de gestão de obras — integra Foton/Redmine com MundoAEC.

---

## Descrição

O `foton_procedural_motor` implementa um motor de validação com 6 gates de consistência (G1-G6) para gestão de projetos de construção civil. Ele estende o Redmine com:

- **8 trackers**: Atividade, Cenário, Cotação, Contrato, Diário de Obra, RFI, Change Order, Inspeção
- **20+ custom fields**: Estados do motor, resultados dos gates, dados LLM/HITL
- **Gates Engine**: Validação automática G1→G6 (fail-fast) com detecção de transição
- **API Bridge**: 23 endpoints REST para integração com MundoAEC
- **Webhooks**: Notificação bidirecional via HMAC
- **Auto-setup**: Cria trackers, custom fields e workflows automaticamente

---

## Instalação

### Docker (recomendado)

```bash
# Copie o plugin para o diretório de plugins
cp -r foton_procedural_motor /path/to/redmine/plugins/

# Instale dependências
docker compose exec redmine bundle install

# Execute migrations
docker compose exec redmine bundle exec rails db:migrate

# Execute auto-setup (cria trackers, CFs, workflows)
docker compose exec redmine bundle exec rails runner "FotonProceduralMotor::Setup.auto_install!"
```

### Usando Makefile

```bash
cd plugins/foton_procedural_motor
make install    # Instala tudo
make setup      # Cria trackers e custom fields
make test       # Roda testes
make routes     # Mostra rotas do motor
```

---

## Configuração

1. Acesse **Administração → Plugins → Foton Procedural Motor → Configuração**
2. Configure:
   - **Auto Setup**: Criar trackers automaticamente (padrão: sim)
   - **Gate G4 PPC Threshold**: Percentual mínimo de PPC (padrão: 80%)
    - **Gate G5 Change Order Limit**: Limite percentual para Change Orders (padrão: 15%)
   - **HITL Required**: Exigir aprovação humana (padrão: sim)
   - **Webhook URL**: URL do MundoAEC para notificações
   - **Webhook Secret**: Segredo para assinatura HMAC

---

## API Bridge

| Método | Endpoint | Descrição |
|--------|----------|-----------|
| `POST` | `/motor/issues` | Registrar issue no motor |
| `GET` | `/motor/issues/:id` | Consultar metadata do motor |
| `PUT` | `/motor/issues/:id` | Atualizar estado do motor |
| `POST` | `/motor/issues/:id/approve` | Aprovar (valida gates G1-G6) |
| `POST` | `/motor/issues/:id/reject` | Rejeitar com justificativa |
| `GET` | `/motor/issues/:id/gates` | Histórico de execução dos gates |
| `GET` | `/motor/issues/:id/audit` | Log de auditoria |
| `GET` | `/motor/scenarios` | Listar cenários |
| `POST` | `/motor/scenarios` | Criar cenário |
| `POST` | `/motor/scenarios/:id/branch` | Ramificar cenário |
| `POST` | `/motor/scenarios/:id/activate` | Ativar cenário |
| `GET` | `/motor/dashboard` | Dashboard consolidado |

### Exemplo: Registrar issue

```bash
curl -X POST http://foton.lamp.local/motor/issues \
  -H "Content-Type: application/json" \
  -H "X-Redmine-API-Key: YOUR_API_KEY" \
  -d '{"id": 123, "scenario_id": 1}'
```

### Exemplo: Aprovar issue

```bash
curl -X POST http://foton.lamp.local/motor/issues/123/approve
```

Resposta (sucesso):
```json
{
  "status": "approved",
  "gates": [
    {"gate": "G1", "result": "PASS"},
    {"gate": "G2", "result": "PASS"},
    {"gate": "G3", "result": "PASS"},
    {"gate": "G4", "result": "PASS"},
    {"gate": "G5", "result": "PASS"},
    {"gate": "G6", "result": "PASS"}
  ]
}
```

Resposta (bloqueado):
```json
{
  "status": "blocked",
  "gates": [
    {"gate": "G1", "result": "PASS"},
    {"gate": "G2", "result": "FAIL", "reason": "Cost 150000 exceeds budget 100000 by 50%"}
  ]
}
```

---

## Gates de Consistência

| Gate | Nome | Validação |
|------|------|-----------|
| G1 | Precedência WBS | Atividade não inicia sem precedentes concluídos |
| G2 | Orçamento Mínimo | Custo não excedeu baseline sem Change Order |
| G3 | Limite de Cenário | Cenário não aprova sem CO se custo > orçamento |
| G4 | PPC Mínimo | PPC semanal < 80% gera alerta obrigatório |
| G5 | Change Order Limit | Alteração > 15% requer nova licitação |
| G6 | Proteção INCC | INCC não altera contratos averbados |

---

## Estrutura do Plugin

```
foton_procedural_motor/
├── init.rb                          # Registro + patches
├── Gemfile                          # httparty
├── Makefile                         # Comandos de instalação
├── config/
│   ├── routes.rb                    # Rotas da API Bridge
│   └── locales/                     # pt-BR.yml, en.yml
├── app/
│   ├── controllers/motor/           # Issues, Scenarios, Dashboard
│   ├── models/foton_procedural_motor/ # IssueMetadata, GateLog, Scenario, AuditLog
│   └── services/foton_procedural_motor/
│       ├── gates/                   # BaseGate, Engine, G1-G6
│       └── webhook_emitter.rb       # Webhooks HMAC
├── lib/
│   ├── foton_procedural_motor.rb    # Módulo principal
│   └── foton_procedural_motor/
│       ├── hooks.rb                 # CSS injection
│       ├── patches/issue_patch.rb   # after_commit hook
│       └── setup.rb                 # Auto-install
├── db/migrate/                      # 6 migrations
├── assets/stylesheets/              # procedural-motor.css
└── test/                            # 22+ test files
```

---

## Testes

```bash
# Rodar todos os testes
make test

# Rodar teste específico
docker compose exec redmine bundle exec rails test plugins/foton_procedural_motor/test/unit/gates/gate_g1_test.rb
```

---

## Licença

MIT License
