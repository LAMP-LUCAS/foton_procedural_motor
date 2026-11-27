require 'redmine'
require_relative 'lib/foton_procedural_motor'
require_dependency 'issue'

Redmine::Plugin.register :foton_procedural_motor do
  name 'Foton Procedural Motor'
  author 'MundoAEC Team'
  description 'Motor procedural de gestão de obras com gates de consistência G1-G6'
  version '0.2.0'
  url 'https://mundoaec.com'

  project_module :procedural_motor do
    permission :view_motor_dashboard,    { motor: [:dashboard] }
    permission :manage_motor_issues,     { motor: [:create, :update, :approve, :reject] }
    permission :manage_motor_scenarios,  { motor: [:create_scenario, :delete_scenario, :activate, :archive, :branch] }
    permission :view_motor_audit,        { motor: [:audit_log, :gates] }
  end

  settings partial: 'foton_procedural_motor/settings', default: {
    auto_setup_trackers: '1',
    gate_g4_ppc_threshold: '80',
    gate_g5_change_order_limit: '15',
    hitl_required: '1',
    webhook_secret: '',
    mundoaec_webhook_url: '',
    # ADR-141 D3 — HMAC compartilhado com o plugin Kong `maec-identity`.
    # Vazio por padrão = fail-closed. O valor é gravado no deploy via
    # `rails runner`, nunca versionado nem impresso.
    mundoaec_identity_secret: ''
  }
end

Rails.configuration.to_prepare do
  unless Issue.included_modules.include?(FotonProceduralMotor::Patches::IssuePatch)
    Issue.send(:include, FotonProceduralMotor::Patches::IssuePatch)
  end
end

Rails.configuration.after_initialize do
  # Guard de schema. `Setting.plugin_...` consulta a tabela `settings`, que
  # ainda não existe quando o banco é novo — e é exatamente o caso de
  # `RAILS_ENV=test rake db:migrate`, que carrega o environment (e portanto os
  # plugins) ANTES de criar qualquer tabela. Sem este guard o primeiro
  # bootstrap de um banco de teste morre em
  #   PG::UndefinedTable: relation "settings" does not exist
  # e o ambiente `test` nunca chega a existir.
  #
  # Não é defensive: em produção a tabela sempre existe, então o guard é
  # transparente ali.
  next unless ActiveRecord::Base.connection.table_exists?('settings')

  if Setting.plugin_foton_procedural_motor['auto_setup_trackers'] == '1'
    FotonProceduralMotor::Setup.auto_install!
  end
end
