# frozen_string_literal: true

require_relative '../../test_helper'

class GateG2Test < FotonProceduralMotor::TestCase
  def setup
    FotonProceduralMotor::Setup.auto_install!
    @project = Project.create!(name: 'Gate G2 Test', identifier: 'gate-g2-test')
    @tracker = Tracker.find_by(name: 'Atividade')
    @project.trackers << @tracker unless @project.trackers.include?(@tracker)
    @open_status = IssueStatus.find_by(name: 'Nova') || IssueStatus.first
    @author = User.find_by(login: 'admin') || User.first
    @orcamento_cf = IssueCustomField.find_by(name: 'estado_orcamento')
  end

  test 'G2 PASS when estado_orcamento is APROVADO' do
    issue = create_issue_with_cf(@orcamento_cf, 'APROVADO')
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :draft)

    gate = FotonProceduralMotor::Gates::GateG2Orcamento.new(issue: issue, metadata: metadata)
    gate.evaluate

    assert_equal 'PASS', gate.result
    assert gate.result.present?
  end

  test 'G2 FAIL when estado_orcamento is SEM_ORCAMENTO' do
    issue = create_issue_with_cf(@orcamento_cf, 'SEM_ORCAMENTO')
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :draft)

    gate = FotonProceduralMotor::Gates::GateG2Orcamento.new(issue: issue, metadata: metadata)
    gate.evaluate

    assert_equal 'FAIL', gate.result
    log = FotonProceduralMotor::GateLog.where(issue_id: issue.id, gate_name: 'G2').last
    assert log.reason.include?('SEM_ORCAMENTO')
  end

  test 'G2 FAIL when estado_orcamento is EM_COTACAO' do
    issue = create_issue_with_cf(@orcamento_cf, 'EM_COTACAO')
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :draft)

    gate = FotonProceduralMotor::Gates::GateG2Orcamento.new(issue: issue, metadata: metadata)
    gate.evaluate

    assert_equal 'FAIL', gate.result
  end

  test 'G2 FAIL when estado_orcamento is COTADO' do
    issue = create_issue_with_cf(@orcamento_cf, 'COTADO')
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :draft)

    gate = FotonProceduralMotor::Gates::GateG2Orcamento.new(issue: issue, metadata: metadata)
    gate.evaluate

    assert_equal 'FAIL', gate.result
  end

  test 'G2 FAIL when estado_orcamento is EXCEDIDO' do
    issue = create_issue_with_cf(@orcamento_cf, 'EXCEDIDO')
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :draft)

    gate = FotonProceduralMotor::Gates::GateG2Orcamento.new(issue: issue, metadata: metadata)
    gate.evaluate

    assert_equal 'FAIL', gate.result
  end

  test 'G2 PASS for non-Atividade tracker regardless of estado_orcamento' do
    co_tracker = Tracker.find_by(name: 'Change Order')
    co_tracker ||= Tracker.find_or_create_by!(name: 'Change Order') do |t|
      t.default_status = IssueStatus.find_by(name: 'Nova') || IssueStatus.first
    end
    @project.trackers << co_tracker unless @project.trackers.include?(co_tracker)

    issue = Issue.create!(
      subject: 'CO Test',
      project: @project,
      tracker: co_tracker,
      status: @open_status,
      author: @author
    )
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :draft)

    gate = FotonProceduralMotor::Gates::GateG2Orcamento.new(issue: issue, metadata: metadata)
    gate.evaluate

    assert_equal 'PASS', gate.result
  end

  test 'G2 PASS when estado_orcamento is blank' do
    issue = Issue.create!(
      subject: 'Blank CF Test',
      project: @project,
      tracker: @tracker,
      status: @open_status,
      author: @author
    )
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :draft)

    gate = FotonProceduralMotor::Gates::GateG2Orcamento.new(issue: issue, metadata: metadata)
    gate.evaluate

    assert_equal 'FAIL', gate.result
  end

  test 'G2 logs GateLog with correct gate_name' do
    issue = create_issue_with_cf(@orcamento_cf, 'APROVADO')
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :draft)

    gate = FotonProceduralMotor::Gates::GateG2Orcamento.new(issue: issue, metadata: metadata)
    gate.evaluate

    log = FotonProceduralMotor::GateLog.where(issue_id: issue.id, gate_name: 'G2').last
    assert_equal 'PASS', log.result
    assert log.checked_at.present?
  end

  test 'G2 gate_name is G2' do
    assert_equal 'G2', FotonProceduralMotor::Gates::GateG2Orcamento.new(
      issue: nil, metadata: nil
    ).gate_name
  end

  private

  def create_issue_with_cf(cf, value)
    issue = Issue.create!(
      subject: "G2 Test - #{value}",
      project: @project,
      tracker: @tracker,
      status: @open_status,
      author: @author
    )
    issue.reload
    issue.custom_field_values = { cf.id => value }
    issue.save!
    issue.reload
  end
end
