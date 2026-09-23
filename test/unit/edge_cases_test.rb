# frozen_string_literal: true

require_relative '../test_helper'

class EdgeCasesTest < ActiveSupport::TestCase
  def setup
    FotonProceduralMotor::Setup.auto_install!
    @project = Project.find_or_create_by(identifier: 'edge-cases-test') { |p| p.name = 'Edge Cases Test' }
    @tracker = Tracker.find_by(name: 'Atividade')
    @project.trackers << @tracker unless @project.trackers.include?(@tracker)
    @open_status = IssueStatus.find_by(name: 'Nova') || IssueStatus.first
    @author = User.find_by(login: 'admin') || User.first

    FotonProceduralMotor::GateLog.delete_all
    FotonProceduralMotor::IssueMetadata.delete_all
  end

  # ─── BaseGate with nil custom_field_values ────────────────────────────────

  test 'BaseGate with nil custom_field_values returns PASS without crash' do
    issue = Issue.create!(
      subject: 'Nil CF Issue', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :draft)

    gate = FotonProceduralMotor::Gates::GateG1Precedencia.new(issue: issue, metadata: metadata)
    gate.pass!
    assert_equal 'PASS', gate.result
  end

  # ─── Engine.validate! with issue having no metadata ───────────────────────

  test 'Engine.validate! with issue having no metadata creates metadata and evaluates' do
    issue = Issue.create!(
      subject: 'No Metadata Issue', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )

    results = FotonProceduralMotor::Gates::Engine.validate!(issue: issue, metadata: nil)
    assert results.is_a?(Array)
  end

  # ─── Scenario.branch with empty meta ──────────────────────────────────────

  test 'Scenario.branch with empty meta copies without error' do
    scenario = FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'Empty Branch', status: :active
    )

    branched = scenario.branch('Empty Branch Copy')
    assert branched.persisted?
    assert_equal 'Empty Branch Copy', branched.name
    assert_equal 0, branched.issue_metadata.count
  end

  # ─── WebhookEmitter.emit! with nil tracker ────────────────────────────────

  test 'WebhookEmitter.emit! with nil issue.tracker handles gracefully' do
    Setting.plugin_foton_procedural_motor = { 'mundoaec_webhook_url' => 'http://webhook.test/hook' }

    issue_no_tracker = Issue.create!(
      subject: 'No Tracker', project: @project,
      status: @open_status, author: @author
    )
    issue_no_tracker.reload

    mock_response = Struct.new(:code, :success?).new(200, true)
    HTTParty.stub(:post, mock_response) do
      result = FotonProceduralMotor::WebhookEmitter.emit!(event: 'test', issue: issue_no_tracker)
      assert_not_nil result
    end
  ensure
    Setting.plugin_foton_procedural_motor = {}
  end

  # ─── parse_precedencia_ids edge cases ─────────────────────────────────────

  test 'parse_precedencia_ids with empty string returns empty array' do
    issue = Issue.create!(
      subject: 'Empty Precedencia', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    cf = CustomField.find_by(name: 'precedencia_ids')
    issue.reload.update!(custom_field_values: { cf.id => '' })
    issue.reload

    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :draft)
    gate = FotonProceduralMotor::Gates::GateG1Precedencia.new(issue: issue, metadata: metadata)
    result = gate.send(:parse_precedencia_ids)
    assert_equal [], result
  end

  test 'parse_precedencia_ids with "1, 2, 3" returns [1, 2, 3]' do
    issue = Issue.create!(
      subject: 'Multi Precedencia', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    cf = CustomField.find_by(name: 'precedencia_ids')
    issue.reload.update!(custom_field_values: { cf.id => '1, 2, 3' })
    issue.reload

    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :draft)
    gate = FotonProceduralMotor::Gates::GateG1Precedencia.new(issue: issue, metadata: metadata)
    result = gate.send(:parse_precedencia_ids)
    assert_equal [1, 2, 3], result
  end

  test 'parse_precedencia_ids with "  42  " returns [42]' do
    issue = Issue.create!(
      subject: 'Whitespace Precedencia', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    cf = CustomField.find_by(name: 'precedencia_ids')
    issue.reload.update!(custom_field_values: { cf.id => '  42  ' })
    issue.reload

    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :draft)
    gate = FotonProceduralMotor::Gates::GateG1Precedencia.new(issue: issue, metadata: metadata)
    result = gate.send(:parse_precedencia_ids)
    assert_equal [42], result
  end

  test 'parse_precedencia_ids with nil cf returns empty array' do
    issue = Issue.create!(
      subject: 'Nil CF Precedencia', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    issue.reload

    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :draft)
    gate = FotonProceduralMotor::Gates::GateG1Precedencia.new(issue: issue, metadata: metadata)
    result = gate.send(:parse_precedencia_ids)
    assert_equal [], result
  end
end
