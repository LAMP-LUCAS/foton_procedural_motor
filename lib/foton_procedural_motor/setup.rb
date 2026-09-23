# frozen_string_literal: true

module FotonProceduralMotor
  module Setup
    # D1.1 §2 — 8 trackers do ciclo de vida da construção civil
    TRACKER_DEFS = [
      { name: 'Atividade',      default_status: 'Nova' },
      { name: 'Cenário',        default_status: 'Nova' },
      { name: 'Cotação',        default_status: 'Nova' },
      { name: 'Contrato',       default_status: 'Nova' },
      { name: 'Diário de Obra', default_status: 'Nova' },
      { name: 'RFI',            default_status: 'Nova' },
      { name: 'Change Order',   default_status: 'Nova' },
      { name: 'Inspeção',       default_status: 'Nova' }
    ].freeze

    # D1.1 §3 — Custom fields de domínio (comuns a todos os trackers)
    DOMAIN_FIELD_DEFS = [
      # §3.1 — Campos comuns
      { name: 'codigo_sinapi',              format: 'string',  type: 'Issue' },
      { name: 'uf',                         format: 'list',    type: 'Issue',
        possible_values: %w[AC AL AP AM BA CE DF ES GO MA MT MS MG PA PB PR PE PI RJ RN RS RO RR SC SP SE TO] },
      { name: 'regime',                     format: 'list',    type: 'Issue',
        possible_values: %w[NAO_DESONERADO DESONERADO EMPRESA_PUBLICA] },
      { name: 'unidade',                    format: 'list',    type: 'Issue',
        possible_values: %w[m m2 m3 kg un cx l sc vb vb/dia] },
      { name: 'quantidade',                 format: 'float',   type: 'Issue' },
      { name: 'preco_unitario_sinapi',      format: 'float',   type: 'Issue' },
      { name: 'preco_unitario_cotado',      format: 'float',   type: 'Issue' },
      { name: 'precedencia_ids',            format: 'string',  type: 'Issue' },
      { name: 'percentual_executado',       format: 'float',   type: 'Issue' },
      { name: 'custo_incorrido',            format: 'float',   type: 'Issue' },
      { name: 'data_inicio_prevista',       format: 'date',    type: 'Issue' },
      { name: 'data_fim_prevista',          format: 'date',    type: 'Issue' },
      { name: 'data_inicio_real',           format: 'date',    type: 'Issue' },
      { name: 'data_fim_real',              format: 'date',    type: 'Issue' },

      # §3.2 — Campos de estado tri-dimensional
      { name: 'estado_plano',    format: 'list', type: 'Issue',
        possible_values: %w[PENDENTE EM_REVISAO APROVADO REJEITADO] },
      { name: 'estado_orcamento', format: 'list', type: 'Issue',
        possible_values: %w[SEM_ORCAMENTO EM_COTACAO COTADO APROVADO EXCEDIDO] },
      { name: 'estado_execucao', format: 'list', type: 'Issue',
        possible_values: %w[NAO_INICIADO EM_ANDAMENTO SUSPENSO CONCLUIDO CANCELADO] },

      # §3.3 — Cotação
      { name: 'fornecedor_id',       format: 'int',    type: 'Issue' },
      { name: 'preco_total',         format: 'float',  type: 'Issue' },
      { name: 'prazo_entrega',       format: 'int',    type: 'Issue' },
      { name: 'validade_cotacao',    format: 'date',   type: 'Issue' },

      # §3.4 — Contrato
      { name: 'numero_contrato',     format: 'string', type: 'Issue' },
      { name: 'data_assinatura',     format: 'date',   type: 'Issue' },
      { name: 'valor_total',         format: 'float',  type: 'Issue' },
      { name: 'status_contrato',     format: 'list',   type: 'Issue',
        possible_values: %w[EM_ELABORACAO ASSINADO EM_EXECUCAO SUSPENSO RESCINDIDO ENCERRADO] },

      # §3.5 — Diário de Obra
      { name: 'data_diario',         format: 'date',   type: 'Issue' },
      { name: 'condicoes_clima',     format: 'string', type: 'Issue' },
      { name: 'mao_de_obra',         format: 'float',  type: 'Issue' },
      { name: 'equipamentos',        format: 'string', type: 'Issue' },
      { name: 'ocorrencias',         format: 'text',   type: 'Issue' },

      # §3.6 — RFI
      { name: 'pergunta',            format: 'text',   type: 'Issue' },
      { name: 'resposta',            format: 'text',   type: 'Issue' },
      { name: 'status_rfi',          format: 'list',   type: 'Issue',
        possible_values: %w[ABERTO EM_ANALISE RESPONDIDO CANCELADO] },
      { name: 'prazo_resposta',      format: 'date',   type: 'Issue' },

      # §3.7 — Change Order
      { name: 'justificativa',       format: 'text',   type: 'Issue' },
      { name: 'impacto_custo',       format: 'float',  type: 'Issue' },
      { name: 'impacto_prazo',       format: 'int',    type: 'Issue' },
      { name: 'status_change_order', format: 'list',   type: 'Issue',
        possible_values: %w[PROPOSTO EM_AVALIACAO APROVADO REJEITADO IMPLEMENTADO] },

      # §3.8 — Inspeção
      { name: 'tipo_inspecao',       format: 'list',   type: 'Issue',
        possible_values: %w[QUALIDADE SEGURANCA AMBIENTAL ESTRUTURAL GERAL] },
      { name: 'resultado',           format: 'list',   type: 'Issue',
        possible_values: %w[CONFORME NAO_CONFORME PARCIAL] },
      { name: 'nao_conformidades',   format: 'text',   type: 'Issue' },
      { name: 'prazo_correcao',      format: 'date',   type: 'Issue' },

      # D2.2 §2.6 — Campo INCC (usado pelo G6)
      { name: 'clausula_reajuste_incc', format: 'list', type: 'Issue',
        possible_values: %w[SIM NAO] }
    ].freeze

    # Motor metadata (interno do plugin, não é domínio)
    MOTOR_FIELD_DEFS = [
      { name: 'pm_scenario_id',      format: 'int',    type: 'Issue' },
      { name: 'pm_state',            format: 'list',   type: 'Issue',
        possible_values: %w[draft pending_approval approved rejected executing done] },
      { name: 'pm_gate_g1',          format: 'list',   type: 'Issue',
        possible_values: %w[Yes No] },
      { name: 'pm_gate_g2',          format: 'list',   type: 'Issue',
        possible_values: %w[Yes No] },
      { name: 'pm_gate_g3',          format: 'list',   type: 'Issue',
        possible_values: %w[Yes No] },
      { name: 'pm_gate_g4',          format: 'list',   type: 'Issue',
        possible_values: %w[Yes No] },
      { name: 'pm_gate_g5',          format: 'list',   type: 'Issue',
        possible_values: %w[Yes No] },
      { name: 'pm_gate_g6',          format: 'list',   type: 'Issue',
        possible_values: %w[Yes No] },
      { name: 'pm_gate_g1_log',      format: 'string', type: 'Issue' },
      { name: 'pm_gate_g2_log',      format: 'string', type: 'Issue' },
      { name: 'pm_gate_g3_log',      format: 'string', type: 'Issue' },
      { name: 'pm_gate_g4_log',      format: 'string', type: 'Issue' },
      { name: 'pm_gate_g5_log',      format: 'string', type: 'Issue' },
      { name: 'pm_gate_g6_log',      format: 'string', type: 'Issue' },
      { name: 'pm_suggested_by_llm', format: 'list',   type: 'Issue',
        possible_values: %w[Yes No] },
      { name: 'pm_llm_model',        format: 'string', type: 'Issue' },
      { name: 'pm_hitl_actor',       format: 'int',    type: 'Issue' },
      { name: 'pm_hitl_decision',    format: 'list',   type: 'Issue',
        possible_values: %w[approved rejected] },
      { name: 'pm_hitl_comment',     format: 'string', type: 'Issue' },
      { name: 'pm_parent_issue_id',  format: 'int',    type: 'Issue' }
    ].freeze

    # Todos os custom fields (domínio + motor)
    CUSTOM_FIELD_DEFS = (DOMAIN_FIELD_DEFS + MOTOR_FIELD_DEFS).freeze

    MOTOR_OWNERSHIP_TAG = '[foton-procedural-motor]'.freeze

    def self.auto_install!
      Rails.logger.info '[FotonProceduralMotor] Starting auto-install...'

      create_default_user unless User.find_by(login: 'motor_system')

      trackers = ensure_trackers!
      custom_fields = ensure_custom_fields!
      link_custom_fields(trackers, custom_fields)
      ensure_workflows!(trackers)

      Rails.logger.info '[FotonProceduralMotor] Auto-install complete.'
    end

    def self.reset!
      FotonProceduralMotor::AuditLog.delete_all
      FotonProceduralMotor::GateLog.delete_all
      FotonProceduralMotor::IssueMetadata.delete_all
      FotonProceduralMotor::Scenario.delete_all
      Rails.logger.info '[FotonProceduralMotor] All motor data reset.'
    end

    private_class_method

    def self.create_default_user
      ::User.find_or_create_by!(login: 'motor_system') do |u|
        u.firstname = 'Motor'
        u.lastname = 'System'
        u.mail = 'motor@foton.local'
        u.password = SecureRandom.hex(16)
        u.status = ::User::STATUS_ACTIVE
      end
    end

    def self.ensure_trackers!
      TRACKER_DEFS.map do |defn|
        default_status = ::IssueStatus.find_by(name: defn[:default_status]) || ::IssueStatus.first
        ownership_desc = "#{MOTOR_OWNERSHIP_TAG} Motor procedural tracker: #{defn[:name]}"

        existing = ::Tracker.find_by(name: defn[:name])
        if existing
          unless existing.description&.include?(MOTOR_OWNERSHIP_TAG)
            Rails.logger.warn "[FotonProceduralMotor] Tracker '#{defn[:name]}' exists but is not motor-owned. Skipping."
          end
          next existing
        end

        ::Tracker.create!(
          name: defn[:name],
          default_status: default_status,
          description: ownership_desc
        )
      end
    end

    def self.ensure_custom_fields!
      CUSTOM_FIELD_DEFS.map do |defn|
        ownership_desc = "#{MOTOR_OWNERSHIP_TAG} Motor procedural custom field"

        existing = ::IssueCustomField.find_by(name: defn[:name])
        if existing
          unless existing.description&.include?(MOTOR_OWNERSHIP_TAG)
            Rails.logger.warn "[FotonProceduralMotor] CF '#{defn[:name]}' exists but is not motor-owned. Skipping."
          end
          existing.update_column(:is_for_all, true) unless existing.is_for_all?
          next existing
        end

        field = ::IssueCustomField.create!(
          name: defn[:name],
          field_format: defn[:format],
          is_for_all: true,
          is_filter: true,
          searchable: true,
          description: ownership_desc,
          possible_values: defn[:possible_values]&.join("\n")
        )
        field
      end
    end

    def self.link_custom_fields(trackers, custom_fields)
      trackers.each do |tracker|
        custom_fields.each do |cf|
          unless tracker.custom_field_ids.include?(cf.id)
            tracker.custom_field_ids = (tracker.custom_field_ids + [cf.id]).uniq
          end
        end
      end
    end

    def self.ensure_workflows!(trackers)
      statuses = [
        find_status_by_any_name('Nova', 'New'),
        find_status_by_any_name('Em andamento', 'In Progress'),
        find_status_by_any_name('Resolvida', 'Resolved'),
        find_status_by_any_name('Fechada', 'Closed')
      ].compact.uniq

      gerente_role = ::Role.find_by(name: 'Gerente') || ::Role.first
      return if statuses.empty? || gerente_role.nil?

      trackers.each do |tracker|
        ::WorkflowRule.transaction do
          statuses.each do |old_status|
            statuses.each do |new_status|
              next if old_status.id == new_status.id

              ::WorkflowRule.find_or_create_by!(
                tracker: tracker,
                old_status: old_status,
                new_status: new_status,
                role: gerente_role
              )
            end
          end
        end
      end
    end

    def self.find_status_by_any_name(*names)
      names.each do |name|
        status = ::IssueStatus.find_by(name: name)
        return status if status
      end
      nil
    end
  end
end
