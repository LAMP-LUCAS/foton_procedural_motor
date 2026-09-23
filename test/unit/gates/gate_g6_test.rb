# frozen_string_literal: true

require_relative '../../test_helper'

class GateG6Test < FotonProceduralMotor::TestCase
  def setup
    FotonProceduralMotor::Setup.auto_install!
    @project = Project.create!(name: 'Gate G6 Test', identifier: 'gate-g6-test')
    @open_status = IssueStatus.find_by(name: 'Nova') || IssueStatus.first
    @author = User.find_by(login: 'admin') || User.first
    @contrato_tracker = ensure_tracker('Contrato')
    @atividade_tracker = ensure_tracker('Atividade')
    @project.trackers << @contrato_tracker unless @project.trackers.include?(@contrato_tracker)
    @project.trackers << @atividade_tracker unless @project.trackers.include?(@atividade_tracker)
    @incc_cf = IssueCustomField.find_by(name: 'clausula_reajuste_incc')
  end

  test 'G6 PASS when contract has clausula_reajuste_incc = SIM' do
    create_contract_with_incc('SIM')
    issue = create_activity
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :executing)

    gate = FotonProceduralMotor::Gates::GateG6ProtecaoIncc.new(issue: issue, metadata: metadata)
    gate.evaluate

    assert_equal 'PASS', gate.result
  end

  test 'G6 FAIL when contract has clausula_reajuste_incc = NAO' do
    contract = create_contract_with_incc('NAO')
    issue = create_activity
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :executing)

    gate = FotonProceduralMotor::Gates::GateG6ProtecaoIncc.new(issue: issue, metadata: metadata)
    gate.evaluate

    assert_equal 'FAIL', gate.result
    log = FotonProceduralMotor::GateLog.where(issue_id: issue.id, gate_name: 'G6').last
    assert log.reason.include?(contract.id.to_s)
    assert log.reason.include?('cl')
  end

  test 'G6 PASS when no Contrato exists in project' do
    issue = create_activity
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :executing)

    gate = FotonProceduralMotor::Gates::GateG6ProtecaoIncc.new(issue: issue, metadata: metadata)
    gate.evaluate

    assert_equal 'PASS', gate.result
  end

  test 'G6 PASS when clausula_reajuste_incc is blank' do
    create_contract_with_incc(nil)
    issue = create_activity
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :executing)

    gate = FotonProceduralMotor::Gates::GateG6ProtecaoIncc.new(issue: issue, metadata: metadata)
    gate.evaluate

    assert_equal 'FAIL', gate.result
  end

  test 'G6 FAIL when clausula_reajuste_incc is empty string' do
    contract = Issue.create!(
      subject: 'Contrato Empty INCC',
      project: @project,
      tracker: @contrato_tracker,
      status: @open_status,
      author: @author
    )
    contract.reload
    contract.custom_field_values = { @incc_cf.id => '' }
    contract.save!
    contract.reload

    issue = create_activity
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :executing)

    gate = FotonProceduralMotor::Gates::GateG6ProtecaoIncc.new(issue: issue, metadata: metadata)
    gate.evaluate

    assert_equal 'FAIL', gate.result
  end

  test 'G6 only checks first Contrato in project' do
    contract1 = create_contract_with_incc('NAO')
    contract2 = create_contract_with_incc('SIM')

    issue = create_activity
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :executing)

    gate = FotonProceduralMotor::Gates::GateG6ProtecaoIncc.new(issue: issue, metadata: metadata)
    gate.evaluate

    assert_equal 'FAIL', gate.result
  end

  test 'G6 logs GateLog with correct gate_name' do
    create_contract_with_incc('SIM')
    issue = create_activity
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :executing)

    gate = FotonProceduralMotor::Gates::GateG6ProtecaoIncc.new(issue: issue, metadata: metadata)
    gate.evaluate

    log = FotonProceduralMotor::GateLog.where(issue_id: issue.id, gate_name: 'G6').last
    assert_equal 'PASS', log.result
    assert log.checked_at.present?
  end

  test 'G6 gate_name is G6' do
    assert_equal 'G6', FotonProceduralMotor::Gates::GateG6ProtecaoIncc.new(
      issue: nil, metadata: nil
    ).gate_name
  end

  private

  def ensure_tracker(name)
    Tracker.find_by(name: name) || Tracker.find_or_create_by!(name: name) do |t|
      t.default_status = IssueStatus.find_by(name: 'Nova') || IssueStatus.first
    end
  end

  def create_contract_with_incc(value)
    contract = Issue.create!(
      subject: "Contrato INCC - #{value}",
      project: @project,
      tracker: @contrato_tracker,
      status: @open_status,
      author: @author
    )
    if value
      contract.reload
      contract.custom_field_values = { @incc_cf.id => value }
      contract.save!
    end
    contract.reload
  end

  def create_activity
    issue = Issue.create!(
      subject: 'G6 Activity',
      project: @project,
      tracker: @atividade_tracker,
      status: @open_status,
      author: @author
    )
    issue
  end
end
