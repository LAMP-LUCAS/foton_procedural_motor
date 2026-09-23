# frozen_string_literal: true

require_relative '../../test_helper'

class GateG1PrecedenciaTest < ActiveSupport::TestCase
  def setup
    FotonProceduralMotor::Setup.auto_install!
    @project = Project.create!(name: 'Test Project', identifier: "test-proj-#{SecureRandom.hex(4)}")
    @tracker = Tracker.find_by(name: 'Atividade')
    @project.trackers << @tracker unless @project.trackers.include?(@tracker)
    @open_status = IssueStatus.find_by(name: 'Nova') || IssueStatus.first
    @author = User.find_by(login: 'admin') || User.first

    @estado_plano_cf = CustomField.find_by(name: 'estado_plano')
    @precedencia_cf = CustomField.find_by(name: 'precedencia_ids')
  end

  test 'passes when predecessor list is empty' do
    issue = Issue.create!(
      subject: 'No predecessors', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    issue.reload
    issue.update!(custom_field_values: { @estado_plano_cf.id => 'EM_REVISAO' })
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id)

    gate = FotonProceduralMotor::Gates::GateG1Precedencia.new(issue: issue, metadata: metadata)
    gate.evaluate

    assert_equal 'PASS', gate.result
    assert_equal 'G1', gate.gate_name
  end

  test 'passes when all predecessors have estado_plano = APROVADO' do
    pred1 = Issue.create!(
      subject: 'Pred 1', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    pred1.reload
    pred1.update!(custom_field_values: { @estado_plano_cf.id => 'APROVADO' })

    pred2 = Issue.create!(
      subject: 'Pred 2', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    pred2.reload
    pred2.update!(custom_field_values: { @estado_plano_cf.id => 'APROVADO' })

    issue = Issue.create!(
      subject: 'Dependent', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    issue.reload
    issue.update!(custom_field_values: {
      @estado_plano_cf.id => 'EM_REVISAO',
      @precedencia_cf.id => "#{pred1.id},#{pred2.id}"
    })
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id)

    gate = FotonProceduralMotor::Gates::GateG1Precedencia.new(issue: issue.reload, metadata: metadata)
    gate.evaluate

    assert_equal 'PASS', gate.result
  end

  test 'fails when predecessors not APROVADO' do
    pred1 = Issue.create!(
      subject: 'Pending pred', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    pred1.reload
    pred1.update!(custom_field_values: { @estado_plano_cf.id => 'PENDENTE' })

    issue = Issue.create!(
      subject: 'Dependent', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    issue.reload
    issue.update!(custom_field_values: {
      @estado_plano_cf.id => 'EM_REVISAO',
      @precedencia_cf.id => pred1.id.to_s
    })
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id)

    gate = FotonProceduralMotor::Gates::GateG1Precedencia.new(issue: issue.reload, metadata: metadata)
    gate.evaluate

    assert_equal 'FAIL', gate.result
    last_log = FotonProceduralMotor::GateLog.where(issue_id: issue.id, gate_name: 'G1').order(checked_at: :desc).first
    assert_includes last_log.reason, pred1.id.to_s
  end

  test 'creates gate log on evaluation' do
    issue = Issue.create!(
      subject: 'Log test', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    issue.reload
    issue.update!(custom_field_values: { @estado_plano_cf.id => 'EM_REVISAO' })
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id)

    assert_difference 'FotonProceduralMotor::GateLog.count', 1 do
      gate = FotonProceduralMotor::Gates::GateG1Precedencia.new(issue: issue.reload, metadata: metadata)
      gate.evaluate
    end
  end
end
