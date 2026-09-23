# frozen_string_literal: true

require_relative '../test_helper'

class IssueMetadataTest < ActiveSupport::TestCase
  def setup
    FotonProceduralMotor::Setup.auto_install!
    @project = Project.create!(name: 'Meta Test', identifier: 'meta-test')
    @tracker = Tracker.find_by(name: 'Atividade')
    @project.trackers << @tracker unless @project.trackers.include?(@tracker)
    @open_status = IssueStatus.find_by(name: 'Nova') || IssueStatus.first
    @author = User.find_by(login: 'admin') || User.first
  end

  test 'creates metadata with default draft state' do
    issue = Issue.create!(subject: 'Metadata test', project: @project, tracker: @tracker, status: @open_status, author: @author)
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id)

    assert_equal 'draft', metadata.pm_state
    assert metadata.persisted?
  end

  test 'validates issue_id uniqueness' do
    issue = Issue.create!(subject: 'Unique test', project: @project, tracker: @tracker, status: @open_status, author: @author)
    FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id)

    duplicate = FotonProceduralMotor::IssueMetadata.new(issue_id: issue.id)
    assert_not duplicate.valid?
    assert_includes duplicate.errors[:issue_id], 'has already been taken'
  end

  test 'can transition through states' do
    issue = Issue.create!(subject: 'State test', project: @project, tracker: @tracker, status: @open_status, author: @author)
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id)

    assert_equal 'draft', metadata.pm_state

    metadata.update!(pm_state: :pending_approval)
    assert_equal 'pending_approval', metadata.pm_state

    metadata.update!(pm_state: :approved)
    assert_equal 'approved', metadata.pm_state
  end

  test 'gate_result returns latest gate log' do
    issue = Issue.create!(subject: 'Gate result test', project: @project, tracker: @tracker, status: @open_status, author: @author)
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id)

    FotonProceduralMotor::GateLog.create!(
      issue_id: issue.id, gate_name: 'G1', result: 'PASS', checked_at: 1.hour.ago
    )
    FotonProceduralMotor::GateLog.create!(
      issue_id: issue.id, gate_name: 'G1', result: 'FAIL', checked_at: Time.current
    )

    latest = metadata.gate_result('G1')
    assert_equal 'FAIL', latest.result
  end
end
