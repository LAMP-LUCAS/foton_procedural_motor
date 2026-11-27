# frozen_string_literal: true

module FotonProceduralMotor
  # D1.1 §2 — Trackers canônicos do ciclo de vida da construção civil
  TRACKER_DEFAULT_NAMES = [
    'Atividade',
    'Cenário',
    'Cotação',
    'Contrato',
    'Diário de Obra',
    'RFI',
    'Change Order',
    'Inspeção'
  ].freeze

  GATE_DEFAULT_NAMES = %w[G1 G2 G3 G4 G5 G6].freeze

  def self.tracker_names
    TRACKER_DEFAULT_NAMES
  end

  def self.gate_names
    GATE_DEFAULT_NAMES
  end

  # D1.1 §4.1 — Estado do plano (Conway: ciclo PENDENTE→EM_REVISAO→APROVADO/REJEITADO→PENDENTE)
  ESTADO_PLANO_VALUES = %w[PENDENTE EM_REVISAO APROVADO REJEITADO].freeze

  # D1.1 §4.2 — Estado orçamentário
  ESTADO_ORCAMENTO_VALUES = %w[SEM_ORCAMENTO EM_COTACAO COTADO APROVADO EXCEDIDO].freeze

  # D1.1 §4.3 — Estado de execução
  ESTADO_EXECUCAO_VALUES = %w[NAO_INICIADO EM_ANDAMENTO SUSPENSO CONCLUIDO CANCELADO].freeze

  def self.trackers_installed?
    tracker_names.all? { |name| ::Tracker.exists?(name: name) }
  end

  # Backward-compatible aliases
  TRACKER_NAMES = tracker_names.freeze
  GATE_NAMES = gate_names.freeze

  def self.settings
    Setting.plugin_foton_procedural_motor || {}
  end

  def self.webhook_secret
    ENV['FOTON_WEBHOOK_SECRET'].presence || settings['webhook_secret']
  end

  # ADR-141 D3 / SPEC-RULE-078: segredo HMAC compartilhado com o Kong.
  # Preferimos o setting do plugin (gravado por `rails runner` no deploy, sem
  # impressão); a variável de ambiente é apenas fallback operacional.
  def self.identity_secret
    configured = settings['mundoaec_identity_secret'].to_s
    configured.empty? ? ENV.fetch('MUNDOAEC_IDENTITY_HMAC_SECRET', '').to_s : configured
  end

  def self.gate_threshold(gate)
    case gate
    when :g4 then (settings['gate_g4_ppc_threshold'] || 80).to_i
    when :g5 then (settings['gate_g5_change_order_limit'] || 15).to_i
    else nil
    end
  end

  # Helpers para leitura de custom fields do domínio
  def self.cf_value(issue, field_name)
    cf = ::CustomField.find_by(name: field_name)
    return nil unless cf
    issue.custom_field_value(cf)
  end

  def self.cf_value_changed?(issue, field_name)
    cf = ::CustomField.find_by(name: field_name)
    return false unless cf
    issue.custom_field_value_changed?(cf.id)
  end
end
