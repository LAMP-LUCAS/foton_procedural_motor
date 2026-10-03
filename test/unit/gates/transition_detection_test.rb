# frozen_string_literal: true

require_relative '../../test_helper'

class TransitionDetectionTest < ActiveSupport::TestCase
  def setup
    FotonProceduralMotor::Setup.auto_install!
    @project = Project.find_or_create_by(identifier: 'transition-test') { |p| p.name = 'Transition Test' }
    @tracker = Tracker.find_by(name: 'Atividade')
    @project.trackers << @tracker unless @project.trackers.include?(@tracker)
    @author = User.find_by(login: 'admin') || User.first
    @status = IssueStatus.find_by(name: 'Nova') || IssueStatus.first
  end

  # ─── G1: Só avalia quando estado_plano ou estado_execucao mudam ───────

  test 'G1 skips when neither estado_plano nor estado_execucao changed' do
    issue = create_motor_issue(precedencia_ids: '1,2')
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :draft)

    # Simulate save WITHOUT changing estado_plano or estado_execucao
    issue.update(subject: 'Updated subject only')

    gate = FotonProceduralMotor::Gates::GateG1Precedencia.new(issue: issue, metadata: metadata)
    assert_equal :skip, gate.transition_relevant?, 'G1 should skip when no relevant fields changed'
  end

  test 'G1 evaluates when estado_plano changes' do
    issue = create_motor_issue(estado_plano: 'PENDENTE')
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :draft)

    cf = ::CustomField.find_by(name: 'estado_plano')
    issue.custom_field_values = { cf.id => 'EM_REVISAO' }
    issue.save!

    gate = FotonProceduralMotor::Gates::GateG1Precedencia.new(issue: issue, metadata: metadata)
    assert gate.transition_relevant?, 'G1 should evaluate when estado_plano changed'
  end

  test 'G1 evaluates when estado_execucao changes' do
    issue = create_motor_issue(estado_execucao: 'NAO_INICIADO')
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :draft)

    cf = ::CustomField.find_by(name: 'estado_execucao')
    issue.custom_field_values = { cf.id => 'EM_ANDAMENTO' }
    issue.save!

    gate = FotonProceduralMotor::Gates::GateG1Precedencia.new(issue: issue, metadata: metadata)
    assert gate.transition_relevant?, 'G1 should evaluate when estado_execucao changed'
  end

  # ─── G2: Só avalia quando estado_execucao muda para EM_ANDAMENTO ──────

  test 'G2 skips when estado_execucao did not change' do
    issue = create_motor_issue(estado_orcamento: 'APROVADO')
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :draft)

    issue.update(subject: 'No state change')

    gate = FotonProceduralMotor::Gates::GateG2Orcamento.new(issue: issue, metadata: metadata)
    assert_equal :skip, gate.transition_relevant?, 'G2 should skip when estado_execucao unchanged'
  end

  test 'G2 evaluates when estado_execucao changes' do
    issue = create_motor_issue(estado_execucao: 'NAO_INICIADO', estado_orcamento: 'EM_COTACAO')
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :draft)

    cf = ::CustomField.find_by(name: 'estado_execucao')
    issue.custom_field_values = { cf.id => 'EM_ANDAMENTO' }
    issue.save!

    gate = FotonProceduralMotor::Gates::GateG2Orcamento.new(issue: issue, metadata: metadata)
    assert gate.transition_relevant?, 'G2 should evaluate when estado_execucao changed'
  end

  # ─── G3: Só avalia quando custo_incorrido ou percentual_executado muda ─

  test 'G3 skips when custo_incorrido and percentual_executado unchanged' do
    issue = create_motor_issue(custo_incorrido: 100.0)
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :draft)

    issue.update(subject: 'No cost change')

    gate = FotonProceduralMotor::Gates::GateG3LimiteCenario.new(issue: issue, metadata: metadata)
    assert_equal :skip, gate.transition_relevant?, 'G3 should skip when cost fields unchanged'
  end

  test 'G3 evaluates when custo_incorrido changes' do
    issue = create_motor_issue(custo_incorrido: 100.0)
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :draft)

    cf = ::CustomField.find_by(name: 'custo_incorrido')
    issue.custom_field_values = { cf.id => '500.0' }
    issue.save!

    gate = FotonProceduralMotor::Gates::GateG3LimiteCenario.new(issue: issue, metadata: metadata)
    assert gate.transition_relevant?, 'G3 should evaluate when custo_incorrido changed'
  end

  test 'G3 evaluates when percentual_executado changes' do
    issue = create_motor_issue(percentual_executado: 10.0)
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :draft)

    cf = ::CustomField.find_by(name: 'percentual_executado')
    issue.custom_field_values = { cf.id => '50.0' }
    issue.save!

    gate = FotonProceduralMotor::Gates::GateG3LimiteCenario.new(issue: issue, metadata: metadata)
    assert gate.transition_relevant?, 'G3 should evaluate when percentual_executado changed'
  end

  # ─── G4: Só avalia quando estado_plano muda para APROVADO ────────────

  test 'G4 skips when estado_plano did not change to APROVADO' do
    issue = create_motor_issue(estado_plano: 'PENDENTE')
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :draft)

    issue.update(subject: 'No plan change')

    gate = FotonProceduralMotor::Gates::GateG4Ppc.new(issue: issue, metadata: metadata)
    assert_equal :skip, gate.transition_relevant?, 'G4 should skip when estado_plano unchanged'
  end

  test 'G4 evaluates when estado_plano changes to APROVADO' do
    issue = create_motor_issue(estado_plano: 'EM_REVISAO')
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :draft)

    cf = ::CustomField.find_by(name: 'estado_plano')
    issue.custom_field_values = { cf.id => 'APROVADO' }
    issue.save!

    gate = FotonProceduralMotor::Gates::GateG4Ppc.new(issue: issue, metadata: metadata)
    assert gate.transition_relevant?, 'G4 should evaluate when estado_plano changed to APROVADO'
  end

  # ─── G5: Só avalia quando status_change_order muda para APROVADO ─────

  test 'G5 skips when tracker is not Change Order' do
    issue = create_motor_issue
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :draft)

    gate = FotonProceduralMotor::Gates::GateG5ChangeOrder.new(issue: issue, metadata: metadata)
    assert_equal :skip, gate.transition_relevant?, 'G5 should skip for non-Change Order tracker'
  end

  # ─── G6: Só avalia quando status_contrato muda para EM_EXECUCAO ──────

  test 'G6 skips when tracker is not Contrato' do
    issue = create_motor_issue
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :draft)

    gate = FotonProceduralMotor::Gates::GateG6ProtecaoIncc.new(issue: issue, metadata: metadata)
    assert_equal :skip, gate.transition_relevant?, 'G6 should skip for non-Contrato tracker'
  end

  # ─── Engine integration: skip when no transition ─────────────────────

  test 'Engine skips gate when transition_relevant? returns :skip' do
    issue = create_motor_issue(precedencia_ids: '1,2')
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :draft)

    # Save without changing any gate-relevant fields
    issue.update(subject: ' Innocuous update')

    results = FotonProceduralMotor::Gates::Engine.validate!(
      issue: issue, metadata: metadata, operation: 'create'
    )

    # All gates should be PASS (skipped gates return PASS)
    assert results.all? { |r| r[:result] == 'PASS' },
           "Expected all gates to PASS (skip), got: #{results.map { |r| "#{r[:gate]}=#{r[:result]}" }.join(', ')}"
  end

  private

  def create_motor_issue(attrs = {})
    defaults = {
      subject: "Transition Test #{Time.now.to_i}",
      project: @project,
      tracker: @tracker,
      status: @status,
      author: @author
    }

    issue = ::Issue.new(defaults.merge(attrs))

    # Set custom fields if provided
    cf_values = {}
    cf_values['estado_plano'] = attrs[:estado_plano] if attrs[:estado_plano]
    cf_values['estado_orcamento'] = attrs[:estado_orcamento] if attrs[:estado_orcamento]
    cf_values['estado_execucao'] = attrs[:estado_execucao] if attrs[:estado_execucao]
    cf_values['custo_incorrido'] = attrs[:custo_incorrido]&.to_s if attrs[:custo_incorrido]
    cf_values['percentual_executado'] = attrs[:percentual_executado]&.to_s if attrs[:percentual_executado]
    cf_values['precedencia_ids'] = attrs[:precedencia_ids] if attrs[:precedencia_ids]

    issue.save!

    if cf_values.present?
      cf_values.each do |name, value|
        cf = ::CustomField.find_by(name: name)
        next unless cf
        issue.custom_field_values = { cf.id => value }
      end
      issue.save!
    end

    issue
  end
end
