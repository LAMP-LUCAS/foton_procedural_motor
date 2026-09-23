# frozen_string_literal: true

require_relative '../../test_helper'

class GateG3Test < FotonProceduralMotor::TestCase
  def setup
    FotonProceduralMotor::Setup.auto_install!
    @project = Project.create!(name: 'Gate G3 Test', identifier: 'gate-g3-test')
    @tracker = Tracker.find_by(name: 'Atividade')
    @project.trackers << @tracker unless @project.trackers.include?(@tracker)
    @open_status = IssueStatus.find_by(name: 'Nova') || IssueStatus.first
    @author = User.find_by(login: 'admin') || User.first
    @custo_cf = IssueCustomField.find_by(name: 'custo_incorrido')
    @contrato_cf = IssueCustomField.find_by(name: 'valor_total')
  end

  test 'G3 PASS when custo_incorrido <= valor_contrato' do
    issue = create_issue_with_costs(100_000, 150_000)
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :executing)

    gate = FotonProceduralMotor::Gates::GateG3LimiteCenario.new(issue: issue, metadata: metadata)
    gate.evaluate

    assert_equal 'PASS', gate.result
  end

  test 'G3 PASS when custo_incorrido equals valor_contrato' do
    issue = create_issue_with_costs(100_000, 100_000)
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :executing)

    gate = FotonProceduralMotor::Gates::GateG3LimiteCenario.new(issue: issue, metadata: metadata)
    gate.evaluate

    assert_equal 'PASS', gate.result
  end

  test 'G3 FAIL when custo_incorrido > valor_contrato and no approved CO' do
    issue = create_issue_with_costs(200_000, 150_000)
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :executing)

    gate = FotonProceduralMotor::Gates::GateG3LimiteCenario.new(issue: issue, metadata: metadata)
    gate.evaluate

    assert_equal 'FAIL', gate.result
    log = FotonProceduralMotor::GateLog.where(issue_id: issue.id, gate_name: 'G3').last
    assert log.reason.include?('200000.0')
    assert log.reason.include?('150000.0')
  end

  test 'G3 PASS when valor_contrato is zero' do
    issue = create_issue_with_costs(100_000, 0)
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :executing)

    gate = FotonProceduralMotor::Gates::GateG3LimiteCenario.new(issue: issue, metadata: metadata)
    gate.evaluate

    assert_equal 'PASS', gate.result
  end

  test 'G3 WARN when custo_incorrido > valor_contrato but approved CO exists' do
    issue = create_issue_with_costs(200_000, 150_000)
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :executing)

    create_approved_change_order

    gate = FotonProceduralMotor::Gates::GateG3LimiteCenario.new(issue: issue, metadata: metadata)
    gate.evaluate

    assert_equal 'WARN', gate.result
    log = FotonProceduralMotor::GateLog.where(issue_id: issue.id, gate_name: 'G3').last
    assert log.reason.include?('Change Order')
  end

  test 'G3 FAIL when custo_incorrido > valor_contrato and CO is not approved' do
    issue = create_issue_with_costs(200_000, 150_000)
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :executing)

    create_unapproved_change_order

    gate = FotonProceduralMotor::Gates::GateG3LimiteCenario.new(issue: issue, metadata: metadata)
    gate.evaluate

    assert_equal 'FAIL', gate.result
  end

  test 'G3 PASS when custo_incorrido is zero' do
    issue = create_issue_with_costs(0, 150_000)
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :executing)

    gate = FotonProceduralMotor::Gates::GateG3LimiteCenario.new(issue: issue, metadata: metadata)
    gate.evaluate

    assert_equal 'PASS', gate.result
  end

  test 'G3 logs GateLog with correct gate_name' do
    issue = create_issue_with_costs(100_000, 150_000)
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :executing)

    gate = FotonProceduralMotor::Gates::GateG3LimiteCenario.new(issue: issue, metadata: metadata)
    gate.evaluate

    log = FotonProceduralMotor::GateLog.where(issue_id: issue.id, gate_name: 'G3').last
    assert log.checked_at.present?
  end

  test 'G3 gate_name is G3' do
    assert_equal 'G3', FotonProceduralMotor::Gates::GateG3LimiteCenario.new(
      issue: nil, metadata: nil
    ).gate_name
  end

  private

  def create_issue_with_costs(custo, contrato)
    issue = Issue.create!(
      subject: "G3 Test - custo=#{custo} contrato=#{contrato}",
      project: @project,
      tracker: @tracker,
      status: @open_status,
      author: @author
    )
    issue.reload
    issue.custom_field_values = {
      @custo_cf.id => custo.to_s,
      @contrato_cf.id => contrato.to_s
    }
    issue.save!
    issue.reload
  end

  def create_approved_change_order
    co_tracker = ensure_tracker('Change Order')
    @project.trackers << co_tracker unless @project.trackers.include?(co_tracker)

    status_cf = IssueCustomField.find_by(name: 'status_change_order')
    impacto_cf = IssueCustomField.find_by(name: 'impacto_custo')

    co = Issue.create!(
      subject: 'Approved CO',
      project: @project,
      tracker: co_tracker,
      status: @open_status,
      author: @author
    )
    co.reload
    co.custom_field_values = { status_cf.id => 'APROVADO', impacto_cf.id => '50000' }
    co.save!
    co.reload
  end

  def create_unapproved_change_order
    co_tracker = ensure_tracker('Change Order')
    @project.trackers << co_tracker unless @project.trackers.include?(co_tracker)

    status_cf = IssueCustomField.find_by(name: 'status_change_order')
    impacto_cf = IssueCustomField.find_by(name: 'impacto_custo')

    co = Issue.create!(
      subject: 'Unapproved CO',
      project: @project,
      tracker: co_tracker,
      status: @open_status,
      author: @author
    )
    co.reload
    co.custom_field_values = { status_cf.id => 'PROPOSTO', impacto_cf.id => '50000' }
    co.save!
    co.reload
  end

  def ensure_tracker(name)
    Tracker.find_by(name: name) || Tracker.find_or_create_by!(name: name) do |t|
      t.default_status = IssueStatus.find_by(name: 'Nova') || IssueStatus.first
    end
  end
end
