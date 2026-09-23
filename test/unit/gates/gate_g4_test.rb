# frozen_string_literal: true

require_relative '../../test_helper'

class GateG4Test < FotonProceduralMotor::TestCase
  def setup
    FotonProceduralMotor::Setup.auto_install!
    @project = Project.create!(name: 'Gate G4 Test', identifier: 'gate-g4-test')
    @tracker = Tracker.find_by(name: 'Atividade')
    @project.trackers << @tracker unless @project.trackers.include?(@tracker)
    @open_status = IssueStatus.find_by(name: 'Nova') || IssueStatus.first
    @author = User.find_by(login: 'admin') || User.first
    @precedencia_cf = IssueCustomField.find_by(name: 'precedencia_ids')
    @execucao_cf = IssueCustomField.find_by(name: 'estado_execucao')
  end

  test 'G4 PASS when no predecessors' do
    issue = Issue.create!(
      subject: 'G4 No Predecessors',
      project: @project,
      tracker: @tracker,
      status: @open_status,
      author: @author
    )
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :executing)

    gate = FotonProceduralMotor::Gates::GateG4Ppc.new(issue: issue, metadata: metadata)
    gate.evaluate

    assert_equal 'PASS', gate.result
  end

  test 'G4 PASS when PPC >= 80%' do
    predecessor = create_predecessor('CONCLUIDO')
    successor = Issue.create!(
      subject: 'G4 Successor',
      project: @project,
      tracker: @tracker,
      status: @open_status,
      author: @author
    )
    cf_value = CustomValue.find_or_initialize_by(customized: successor, custom_field: @precedencia_cf)
    cf_value.value = predecessor.id.to_s
    cf_value.save!
    successor.reload
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: successor.id, pm_state: :executing)

    gate = FotonProceduralMotor::Gates::GateG4Ppc.new(issue: successor, metadata: metadata)
    gate.evaluate

    assert_equal 'PASS', gate.result
  end

  test 'G4 FAIL when PPC < 80%' do
    pred1 = create_predecessor('CONCLUIDO')
    pred2 = create_predecessor('EM_ANDAMENTO')
    pred3 = create_predecessor('EM_ANDAMENTO')
    pred4 = create_predecessor('EM_ANDAMENTO')

    successor = Issue.create!(
      subject: 'G4 Low PPC',
      project: @project,
      tracker: @tracker,
      status: @open_status,
      author: @author
    )
    cf_value = CustomValue.find_or_initialize_by(customized: successor, custom_field: @precedencia_cf)
    cf_value.value = [pred1.id, pred2.id, pred3.id, pred4.id].join(',')
    cf_value.save!
    successor.reload
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: successor.id, pm_state: :executing)

    gate = FotonProceduralMotor::Gates::GateG4Ppc.new(issue: successor, metadata: metadata)
    gate.evaluate

    assert_equal 'FAIL', gate.result
    log = FotonProceduralMotor::GateLog.where(issue_id: successor.id, gate_name: 'G4').last
    assert log.reason.include?('25.0%')
  end

  test 'G4 PASS when all predecessors are CONCLUIDO' do
    pred1 = create_predecessor('CONCLUIDO')
    pred2 = create_predecessor('CONCLUIDO')

    successor = Issue.create!(
      subject: 'G4 All Done',
      project: @project,
      tracker: @tracker,
      status: @open_status,
      author: @author
    )
    cf_value = CustomValue.find_or_initialize_by(customized: successor, custom_field: @precedencia_cf)
    cf_value.value = [pred1.id, pred2.id].join(',')
    cf_value.save!
    successor.reload
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: successor.id, pm_state: :executing)

    gate = FotonProceduralMotor::Gates::GateG4Ppc.new(issue: successor, metadata: metadata)
    gate.evaluate

    assert_equal 'PASS', gate.result
  end

  test 'G4 PPC calculation is accurate with mixed states' do
    pred1 = create_predecessor('CONCLUIDO')
    pred2 = create_predecessor('CONCLUIDO')
    pred3 = create_predecessor('EM_ANDAMENTO')

    successor = Issue.create!(
      subject: 'G4 Mixed PPC',
      project: @project,
      tracker: @tracker,
      status: @open_status,
      author: @author
    )
    cf_value = CustomValue.find_or_initialize_by(customized: successor, custom_field: @precedencia_cf)
    cf_value.value = [pred1.id, pred2.id, pred3.id].join(',')
    cf_value.save!
    successor.reload
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: successor.id, pm_state: :executing)

    gate = FotonProceduralMotor::Gates::GateG4Ppc.new(issue: successor, metadata: metadata)
    gate.evaluate

    assert_equal 'FAIL', gate.result
    log = FotonProceduralMotor::GateLog.where(issue_id: successor.id, gate_name: 'G4').last
    assert log.reason.include?('66.67%')
  end

  test 'G4 PASS when predecessor IDs are blank' do
    issue = Issue.create!(
      subject: 'G4 Blank IDs',
      project: @project,
      tracker: @tracker,
      status: @open_status,
      author: @author
    )
    cf_value = CustomValue.find_or_initialize_by(customized: issue, custom_field: @precedencia_cf)
    cf_value.value = '  , , '
    cf_value.save!
    issue.reload
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :executing)

    gate = FotonProceduralMotor::Gates::GateG4Ppc.new(issue: issue, metadata: metadata)
    gate.evaluate

    assert_equal 'PASS', gate.result
  end

  test 'G4 logs GateLog with correct gate_name' do
    issue = Issue.create!(
      subject: 'G4 Log Test',
      project: @project,
      tracker: @tracker,
      status: @open_status,
      author: @author
    )
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :executing)

    gate = FotonProceduralMotor::Gates::GateG4Ppc.new(issue: issue, metadata: metadata)
    gate.evaluate

    log = FotonProceduralMotor::GateLog.where(issue_id: issue.id, gate_name: 'G4').last
    assert_equal 'PASS', log.result
    assert log.checked_at.present?
  end

  test 'G4 gate_name is G4' do
    assert_equal 'G4', FotonProceduralMotor::Gates::GateG4Ppc.new(
      issue: nil, metadata: nil
    ).gate_name
  end

  private

  def create_predecessor(estado_execucao)
    issue = Issue.create!(
      subject: "Predecessor - #{estado_execucao}",
      project: @project,
      tracker: @tracker,
      status: @open_status,
      author: @author
    )
    cf_value = CustomValue.find_or_initialize_by(customized: issue, custom_field: @execucao_cf)
    cf_value.value = estado_execucao
    cf_value.save!
    issue.reload
  end
end
