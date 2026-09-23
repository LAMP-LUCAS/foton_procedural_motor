# frozen_string_literal: true

require_relative '../../test_helper'

class GateG5Test < FotonProceduralMotor::TestCase
  def setup
    FotonProceduralMotor::Setup.auto_install!
    @project = Project.create!(name: 'Gate G5 Test', identifier: 'gate-g5-test')
    @open_status = IssueStatus.find_by(name: 'Nova') || IssueStatus.first
    @author = User.find_by(login: 'admin') || User.first
    @co_tracker = ensure_tracker('Change Order')
    @contrato_tracker = ensure_tracker('Contrato')
    @project.trackers << @co_tracker unless @project.trackers.include?(@co_tracker)
    @project.trackers << @contrato_tracker unless @project.trackers.include?(@contrato_tracker)
    @status_co_cf = IssueCustomField.find_by(name: 'status_change_order')
    @impacto_cf = IssueCustomField.find_by(name: 'impacto_custo')
    @valor_total_cf = IssueCustomField.find_by(name: 'valor_total')
  end

  test 'G5 PASS when not a Change Order issue' do
    atividade_tracker = Tracker.find_by(name: 'Atividade')
    @project.trackers << atividade_tracker unless @project.trackers.include?(atividade_tracker)

    issue = Issue.create!(
      subject: 'Atividade Issue',
      project: @project,
      tracker: atividade_tracker,
      status: @open_status,
      author: @author
    )
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :executing)

    gate = FotonProceduralMotor::Gates::GateG5ChangeOrder.new(issue: issue, metadata: metadata)
    gate.evaluate

    assert_equal 'PASS', gate.result
  end

  test 'G5 PASS when no Contrato in project' do
    co = create_change_order('APROVADO', 50_000)
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: co.id, pm_state: :executing)

    gate = FotonProceduralMotor::Gates::GateG5ChangeOrder.new(issue: co, metadata: metadata)
    gate.evaluate

    assert_equal 'PASS', gate.result
  end

  test 'G5 PASS when contract valor_total is zero' do
    contract = create_contract(0)
    co = create_change_order('APROVADO', 50_000)
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: co.id, pm_state: :executing)

    gate = FotonProceduralMotor::Gates::GateG5ChangeOrder.new(issue: co, metadata: metadata)
    gate.evaluate

    assert_equal 'PASS', gate.result
  end

  test 'G5 PASS when CO impact <= 15% of contract' do
    contract = create_contract(1_000_000)
    create_change_order('APROVADO', 100_000)
    co = create_change_order('APROVADO', 50_000)
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: co.id, pm_state: :executing)

    gate = FotonProceduralMotor::Gates::GateG5ChangeOrder.new(issue: co, metadata: metadata)
    gate.evaluate

    assert_equal 'PASS', gate.result
  end

  test 'G5 FAIL when CO impact > 15% of contract' do
    contract = create_contract(1_000_000)
    create_change_order('APROVADO', 100_000)
    create_change_order('APROVADO', 60_000)
    co = create_change_order('APROVADO', 5_000)
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: co.id, pm_state: :executing)

    gate = FotonProceduralMotor::Gates::GateG5ChangeOrder.new(issue: co, metadata: metadata)
    gate.evaluate

    assert_equal 'FAIL', gate.result
    log = FotonProceduralMotor::GateLog.where(issue_id: co.id, gate_name: 'G5').last
    assert log.reason.include?('16.5%')
    assert log.reason.include?('15.0%')
  end

  test 'G5 only counts approved COs' do
    contract = create_contract(1_000_000)
    create_change_order('APROVADO', 100_000)
    create_change_order('PROPOSTO', 200_000)
    create_change_order('EM_AVALIACAO', 300_000)
    co = create_change_order('APROVADO', 10_000)
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: co.id, pm_state: :executing)

    gate = FotonProceduralMotor::Gates::GateG5ChangeOrder.new(issue: co, metadata: metadata)
    gate.evaluate

    assert_equal 'PASS', gate.result
  end

  test 'G5 PASS when single CO at exactly 15%' do
    contract = create_contract(1_000_000)
    co = create_change_order('APROVADO', 150_000)
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: co.id, pm_state: :executing)

    gate = FotonProceduralMotor::Gates::GateG5ChangeOrder.new(issue: co, metadata: metadata)
    gate.evaluate

    assert_equal 'PASS', gate.result
  end

  test 'G5 logs GateLog with correct gate_name' do
    co_tracker = Tracker.find_by(name: 'Atividade')
    @project.trackers << co_tracker unless @project.trackers.include?(co_tracker)
    issue = Issue.create!(
      subject: 'G5 Log Test',
      project: @project,
      tracker: co_tracker,
      status: @open_status,
      author: @author
    )
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :executing)

    gate = FotonProceduralMotor::Gates::GateG5ChangeOrder.new(issue: issue, metadata: metadata)
    gate.evaluate

    log = FotonProceduralMotor::GateLog.where(issue_id: issue.id, gate_name: 'G5').last
    assert log.checked_at.present?
  end

  test 'G5 gate_name is G5' do
    assert_equal 'G5', FotonProceduralMotor::Gates::GateG5ChangeOrder.new(
      issue: nil, metadata: nil
    ).gate_name
  end

  private

  def ensure_tracker(name)
    Tracker.find_by(name: name) || Tracker.find_or_create_by!(name: name) do |t|
      t.default_status = IssueStatus.find_by(name: 'Nova') || IssueStatus.first
    end
  end

  def create_contract(valor_total)
    contract = Issue.create!(
      subject: 'Contrato Test',
      project: @project,
      tracker: @contrato_tracker,
      status: @open_status,
      author: @author
    )
    contract.reload
    contract.custom_field_values = { @valor_total_cf.id => valor_total.to_s }
    contract.save!
    contract.reload
  end

  def create_change_order(status, impacto)
    co = Issue.create!(
      subject: "CO - #{status} - #{impacto}",
      project: @project,
      tracker: @co_tracker,
      status: @open_status,
      author: @author
    )
    co.reload
    co.custom_field_values = {
      @status_co_cf.id => status,
      @impacto_cf.id => impacto.to_s
    }
    co.save!
    co.reload
  end
end
