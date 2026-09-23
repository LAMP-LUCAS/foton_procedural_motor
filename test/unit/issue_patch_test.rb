# frozen_string_literal: true

require_relative '../test_helper'

class IssuePatchTest < ActiveSupport::TestCase
  def setup
    FotonProceduralMotor::Setup.auto_install!
    @project = Project.find_or_create_by(identifier: 'issue-patch-test') { |p| p.name = 'Issue Patch Test' }
    @tracker = Tracker.find_by(name: 'Atividade')
    @project.trackers << @tracker unless @project.trackers.include?(@tracker)
    @open_status = IssueStatus.find_by(name: 'Nova') || IssueStatus.first
    @author = User.find_by(login: 'admin') || User.first

    FotonProceduralMotor::GateLog.delete_all
    FotonProceduralMotor::IssueMetadata.delete_all
  end

  # ─── after_commit triggers motor evaluation ───────────────────────────────

  test 'Issue save triggers motor evaluation when motor metadata exists' do
    issue = Issue.create!(
      subject: 'Motor Issue', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :draft)

    evaluated = false
    FotonProceduralMotor::Gates::Engine.stub(:validate!, ->(args) { evaluated = true; [] }) do
      issue.update!(subject: 'Updated Motor Issue')
    end

    assert evaluated
  end

  test 'Issue save creates metadata if missing when motor issue' do
    issue = Issue.create!(
      subject: 'New Motor Issue', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )

    assert_not_nil issue.foton_procedural_motor_metadata
  end

  # ─── does NOT trigger for non-motor tracker ───────────────────────────────

  test 'Issue save does NOT trigger motor evaluation when no motor metadata' do
    other_tracker = Tracker.find_by(name: 'Contrato') ||
                    Tracker.find_or_create_by!(name: 'NonMotor') { |t| t.default_status = @open_status }
    @project.trackers << other_tracker unless @project.trackers.include?(other_tracker)

    issue = Issue.create!(
      subject: 'Non-Motor Issue', project: @project, tracker: other_tracker,
      status: @open_status, author: @author
    )

    evaluated = false
    FotonProceduralMotor::Gates::Engine.stub(:validate!, ->(args) { evaluated = true; [] }) do
      issue.update!(subject: 'Updated Non-Motor')
    end

    assert_not evaluated
  end

  # ─── re-entrancy guard ────────────────────────────────────────────────────

  test 'Issue save does NOT trigger when metadata.evaluating is true' do
    issue = Issue.create!(
      subject: 'Re-entrant Issue', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :draft)

    metadata.define_singleton_method(:evaluating?) { true }

    evaluated = false
    FotonProceduralMotor::Gates::Engine.stub(:validate!, ->(args) { evaluated = true; [] }) do
      issue.update!(subject: 'Re-entrant Update')
    end

    assert_not evaluated
  end

  # ─── associations ─────────────────────────────────────────────────────────

  test 'Issue has_one foton_procedural_motor_metadata' do
    issue = Issue.create!(
      subject: 'Assoc Issue', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, pm_state: :draft)

    assert_equal metadata, issue.reload.foton_procedural_motor_metadata
  end

  test 'Issue has_many foton_procedural_motor_gate_logs' do
    issue = Issue.create!(
      subject: 'GateLog Issue', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    FotonProceduralMotor::GateLog.create!(
      issue: issue, gate_name: 'G1', result: 'PASS', checked_at: Time.current
    )

    assert_equal 1, issue.reload.foton_procedural_motor_gate_logs.count
  end
end
