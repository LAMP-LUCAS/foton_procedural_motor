# frozen_string_literal: true

require_relative '../test_helper'

class IssuesControllerTest < ActionDispatch::IntegrationTest
  include Redmine::I18n

  def setup
    FotonProceduralMotor::Setup.auto_install!
    User.current = User.find_by(login: 'admin') || User.first
    @project = Project.find_or_create_by(identifier: 'issues-test') { |p| p.name = 'Issues Test' }
    @tracker = Tracker.find_by(name: 'Atividade')
    @project.trackers << @tracker unless @project.trackers.include?(@tracker)
    @open_status = IssueStatus.find_by(name: 'Nova') || IssueStatus.first
    @author = User.find_by(login: 'admin') || User.first
  end

  # ─── CREATE ───────────────────────────────────────────────────────────────

  test 'POST /motor/projects/:project_id/issues creates issue with metadata' do
    assert_difference ['Issue.count', 'FotonProceduralMotor::IssueMetadata.count'], 1 do
      post "/motor/projects/#{@project.id}/issues", params: {
        subject: 'Nova Atividade Motor',
        tracker_name: 'Atividade',
        description: 'Descrição da atividade'
      }
    end

    assert_response :created
    json = JSON.parse(response.body)
    assert_equal 'draft', json['pm_state']
    assert json['issue_id'].positive?
    # Verify subject was set on the actual issue
    issue = Issue.find(json['issue_id'])
    assert_equal 'Nova Atividade Motor', issue.subject
  end

  test 'POST /motor/projects/:project_id/issues creates audit log' do
    assert_difference 'FotonProceduralMotor::AuditLog.count', 1 do
      post "/motor/projects/#{@project.id}/issues", params: {
        subject: 'Audited Issue',
        tracker_name: 'Atividade'
      }
    end

    log = FotonProceduralMotor::AuditLog.last
    assert_equal 'issue.motor_registered', log.event
  end

  test 'POST /motor/projects/:project_id/issues returns error for invalid tracker' do
    post "/motor/projects/#{@project.id}/issues", params: {
      subject: 'Bad Tracker',
      tracker_name: 'Inexistente'
    }

    assert_response :unprocessable_entity
    json = JSON.parse(response.body)
    assert json['error'].include?('tracker_name')
  end

  test 'POST /motor/projects/:project_id/issues with scenario_id links to scenario' do
    scenario = FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'Linked', status: :active
    )

    post "/motor/projects/#{@project.id}/issues", params: {
      subject: 'Scenario Issue',
      tracker_name: 'Atividade',
      scenario_id: scenario.id
    }

    assert_response :created
    json = JSON.parse(response.body)
    assert_equal scenario.id, json['scenario_id']
  end

  # ─── SHOW ─────────────────────────────────────────────────────────────────

  test 'GET /motor/issues/:id returns issue metadata' do
    issue = Issue.create!(
      subject: 'Show Issue', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    metadata = FotonProceduralMotor::IssueMetadata.create!(
      issue_id: issue.id, pm_state: :approved
    )

    get "/motor/issues/#{issue.id}"

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal issue.id, json['issue_id']
    assert_equal 'approved', json['pm_state']
  end

  test 'GET /motor/issues/:id creates metadata if missing' do
    issue = Issue.create!(
      subject: 'No Metadata', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )

    assert_difference 'FotonProceduralMotor::IssueMetadata.count', 1 do
      get "/motor/issues/#{issue.id}"
    end

    assert_response :success
  end

  # ─── UPDATE ───────────────────────────────────────────────────────────────

  test 'PUT /motor/issues/:id updates pm_state' do
    issue = Issue.create!(
      subject: 'Update Issue', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    FotonProceduralMotor::IssueMetadata.create!(
      issue_id: issue.id, pm_state: :draft
    )

    put "/motor/issues/#{issue.id}", params: {
      pm_state: 'executing'
    }

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 'executing', json['pm_state']
  end

  test 'PUT /motor/issues/:id creates audit log' do
    issue = Issue.create!(
      subject: 'Audit Update', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    FotonProceduralMotor::IssueMetadata.create!(
      issue_id: issue.id, pm_state: :draft
    )

    assert_difference 'FotonProceduralMotor::AuditLog.count', 1 do
      put "/motor/issues/#{issue.id}", params: {
        pm_state: 'approved'
      }
    end

    log = FotonProceduralMotor::AuditLog.last
    assert_equal 'issue.motor_updated', log.event
  end

  # ─── APPROVE ──────────────────────────────────────────────────────────────

  test 'POST /motor/issues/:id/approve with all gates PASS returns approved' do
    issue = Issue.create!(
      subject: 'Approve Issue', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    metadata = FotonProceduralMotor::IssueMetadata.create!(
      issue_id: issue.id, pm_state: :pending_approval
    )

    FotonProceduralMotor::GATE_NAMES.each do |gate_name|
      FotonProceduralMotor::GateLog.create!(
        issue: issue, gate_name: gate_name, result: 'PASS',
        reason: nil, checked_at: Time.current
      )
    end

    post "/motor/issues/#{issue.id}/approve"

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 'approved', json['status']
    assert json['gates'].is_a?(Array)
    metadata.reload
    assert_equal 'approved', metadata.pm_state
  end

  test 'POST /motor/issues/:id/approve with FAIL gate returns blocked' do
    issue = Issue.create!(
      subject: 'Blocked Issue', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    metadata = FotonProceduralMotor::IssueMetadata.create!(
      issue_id: issue.id, pm_state: :pending_approval
    )

    FotonProceduralMotor::GATE_NAMES.each_with_index do |gate_name, i|
      FotonProceduralMotor::GateLog.create!(
        issue: issue, gate_name: gate_name, result: i == 0 ? 'FAIL' : 'PASS',
        reason: i == 0 ? 'Not ready' : nil, checked_at: Time.current
      )
    end

    post "/motor/issues/#{issue.id}/approve"

    assert_response :unprocessable_entity
    json = JSON.parse(response.body)
    assert_equal 'blocked', json['status']
    metadata.reload
    assert_equal 'pending_approval', metadata.pm_state
  end

  test 'POST /motor/issues/:id/approve creates audit log on success' do
    issue = Issue.create!(
      subject: 'Audit Approve', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    FotonProceduralMotor::IssueMetadata.create!(
      issue_id: issue.id, pm_state: :pending_approval
    )

    FotonProceduralMotor::GATE_NAMES.each do |gate_name|
      FotonProceduralMotor::GateLog.create!(
        issue: issue, gate_name: gate_name, result: 'PASS',
        reason: nil, checked_at: Time.current
      )
    end

    assert_difference 'FotonProceduralMotor::AuditLog.count', 2 do
      post "/motor/issues/#{issue.id}/approve"
    end

    events = FotonProceduralMotor::AuditLog.last(2).map(&:event)
    assert_includes events, 'issue.motor_approved'
  end

  test 'POST /motor/issues/:id/approve creates audit log on block' do
    issue = Issue.create!(
      subject: 'Audit Block', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    FotonProceduralMotor::IssueMetadata.create!(
      issue_id: issue.id, pm_state: :pending_approval
    )

    FotonProceduralMotor::GateLog.create!(
      issue: issue, gate_name: 'G1', result: 'FAIL',
      reason: 'Predecessor not approved', checked_at: Time.current
    )
    (FotonProceduralMotor::GATE_NAMES - ['G1']).each do |gate_name|
      FotonProceduralMotor::GateLog.create!(
        issue: issue, gate_name: gate_name, result: 'PASS',
        reason: nil, checked_at: Time.current
      )
    end

    assert_difference 'FotonProceduralMotor::AuditLog.count', 1 do
      post "/motor/issues/#{issue.id}/approve"
    end

    log = FotonProceduralMotor::AuditLog.last
    assert_equal 'issue.approve_blocked', log.event
  end

  # ─── REJECT ───────────────────────────────────────────────────────────────

  test 'POST /motor/issues/:id/reject sets pm_state to rejected' do
    issue = Issue.create!(
      subject: 'Reject Issue', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    metadata = FotonProceduralMotor::IssueMetadata.create!(
      issue_id: issue.id, pm_state: :pending_approval
    )

    post "/motor/issues/#{issue.id}/reject", params: {
      reason: 'Reprovado pelo gestor'
    }

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 'rejected', json['status']
    assert_equal 'Reprovado pelo gestor', json['reason']
    metadata.reload
    assert_equal 'rejected', metadata.pm_state
  end

  test 'POST /motor/issues/:id/reject creates audit log' do
    issue = Issue.create!(
      subject: 'Audit Reject', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    FotonProceduralMotor::IssueMetadata.create!(
      issue_id: issue.id, pm_state: :pending_approval
    )

    assert_difference 'FotonProceduralMotor::AuditLog.count', 2 do
      post "/motor/issues/#{issue.id}/reject", params: {
        reason: 'Quality not met'
      }
    end

    log = FotonProceduralMotor::AuditLog.find_by(event: 'issue.motor_rejected')
    assert_equal 'issue.motor_rejected', log.event
    data = JSON.parse(log.data)
    assert_equal 'Quality not met', data['reason']
  end

  # ─── GATES ────────────────────────────────────────────────────────────────

  test 'GET /motor/issues/:id/gates returns gate logs' do
    issue = Issue.create!(
      subject: 'Gates Issue', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    FotonProceduralMotor::GateLog.create!(
      issue: issue, gate_name: 'G1', result: 'PASS',
      reason: nil, checked_at: Time.current
    )
    FotonProceduralMotor::GateLog.create!(
      issue: issue, gate_name: 'G2', result: 'FAIL',
      reason: 'Budget not approved', checked_at: Time.current
    )

    get "/motor/issues/#{issue.id}/gates"

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 2, json.length
    gate_names = json.map { |g| g['gate'] }
    assert_includes gate_names, 'G1'
    assert_includes gate_names, 'G2'
  end

  test 'GET /motor/issues/:id/gates returns empty array when no logs' do
    issue = Issue.create!(
      subject: 'No Gates', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )

    get "/motor/issues/#{issue.id}/gates"

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal [], json
  end

  # ─── AUDIT ────────────────────────────────────────────────────────────────

  test 'GET /motor/issues/:id/audit returns audit logs' do
    issue = Issue.create!(
      subject: 'Audit Issue', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    FotonProceduralMotor::AuditLog.log!(
      event: 'issue.motor_registered', issue: issue, actor: @author
    )
    FotonProceduralMotor::AuditLog.log!(
      event: 'issue.motor_updated', issue: issue, actor: @author
    )

    get "/motor/issues/#{issue.id}/audit"

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 2, json.length
    events = json.map { |l| l['event'] }
    assert_includes events, 'issue.motor_registered'
    assert_includes events, 'issue.motor_updated'
  end

  test 'GET /motor/issues/:id/audit returns empty array when no logs' do
    issue = Issue.create!(
      subject: 'No Audit', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )

    get "/motor/issues/#{issue.id}/audit"

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal [], json
  end
end
