# frozen_string_literal: true

require_relative '../test_helper'

class ScenariosControllerTest < ActionDispatch::IntegrationTest
  include Redmine::I18n

  def setup
    FotonProceduralMotor::Setup.auto_install!
    User.current = User.find_by(login: 'admin') || User.first
    @project = Project.find_or_create_by(identifier: 'scenario-test') { |p| p.name = 'Scenario Test' }
    @tracker = Tracker.find_by(name: 'Atividade')
    @project.trackers << @tracker unless @project.trackers.include?(@tracker)
    @open_status = IssueStatus.find_by(name: 'Nova') || IssueStatus.first
    @author = User.find_by(login: 'admin') || User.first
    # Clean up from previous test runs (order matters: FK constraints)
    FotonProceduralMotor::GateLog.delete_all
    FotonProceduralMotor::IssueMetadata.delete_all
    FotonProceduralMotor::Scenario.where(project_id: @project.id).delete_all
  end

  # ─── INDEX ────────────────────────────────────────────────────────────────

  test 'GET /motor/scenarios returns all scenarios' do
    FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'Cenário Base', status: :active
    )
    FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'Cenário Alternativo', status: :draft
    )

    get '/motor/scenarios'

    assert_response :success
    json = JSON.parse(response.body)
    assert json.length >= 2
    names = json.map { |s| s['name'] }
    assert_includes names, 'Cenário Base'
    assert_includes names, 'Cenário Alternativo'
  end

  test 'GET /motor/scenarios returns empty array when no scenarios' do
    FotonProceduralMotor::Scenario.delete_all

    get '/motor/scenarios'

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal [], json
  end

  # ─── CREATE ───────────────────────────────────────────────────────────────

  test 'POST /motor/scenarios creates scenario' do
    assert_difference 'FotonProceduralMotor::Scenario.count', 1 do
      post '/motor/scenarios', params: {
        name: 'Novo Cenário',
        budget_baseline: 500_000.00,
        project_id: @project.id
      }
    end

    assert_response :created
    json = JSON.parse(response.body)
    assert_equal 'Novo Cenário', json['name']
    assert_equal @project.id, json['project_id']
    assert_equal 'draft', json['status']
    assert json['budget_baseline'].to_f > 0
  end

  test 'POST /motor/scenarios creates audit log' do
    assert_difference 'FotonProceduralMotor::AuditLog.count', 1 do
      post '/motor/scenarios', params: {
        name: 'Audited Scenario',
        project_id: @project.id
      }
    end

    assert_response :created
    log = FotonProceduralMotor::AuditLog.last
    assert_equal 'scenario.created', log.event
  end

  test 'POST /motor/scenarios returns error for missing name' do
    post '/motor/scenarios', params: {
      budget_baseline: 100_000,
      project_id: @project.id
    }

    assert_response :unprocessable_entity
    json = JSON.parse(response.body)
    assert json['errors'].any? { |e| e.include?('Name') }
  end

  test 'POST /motor/scenarios returns error for duplicate name' do
    FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'Unique Name', status: :draft
    )

    post '/motor/scenarios', params: {
      name: 'Unique Name',
      project_id: @project.id
    }

    assert_response :unprocessable_entity
  end

  # ─── SHOW ─────────────────────────────────────────────────────────────────

  test 'GET /motor/scenarios/:id returns scenario details' do
    scenario = FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'Show Me', status: :active
    )

    get "/motor/scenarios/#{scenario.id}"

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal scenario.id, json['id']
    assert_equal 'Show Me', json['name']
    assert_equal 'active', json['status']
    assert_equal 0, json['issues_count']
  end

  # ─── UPDATE ───────────────────────────────────────────────────────────────

  test 'PUT /motor/scenarios/:id updates scenario name' do
    scenario = FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'Old Name', status: :draft
    )

    put "/motor/scenarios/#{scenario.id}", params: {
      name: 'New Name'
    }

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 'New Name', json['name']
    scenario.reload
    assert_equal 'New Name', scenario.name
  end

  # ─── DESTROY (archive) ────────────────────────────────────────────────────

  test 'DELETE /motor/scenarios/:id archives scenario' do
    scenario = FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'To Archive', status: :draft
    )

    delete "/motor/scenarios/#{scenario.id}"

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 'archived', json['status']
    scenario.reload
    assert_equal 'archived', scenario.status
  end

  test 'DELETE /motor/scenarios/:id creates audit log' do
    scenario = FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'Archived', status: :draft
    )

    assert_difference 'FotonProceduralMotor::AuditLog.count', 1 do
      delete "/motor/scenarios/#{scenario.id}"
    end

    log = FotonProceduralMotor::AuditLog.last
    assert_equal 'scenario.archived', log.event
  end

  # ─── ACTIVATE ─────────────────────────────────────────────────────────────

  test 'POST /motor/scenarios/:id/activate sets scenario as active' do
    scenario = FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'Activate Me', status: :draft
    )

    post "/motor/scenarios/#{scenario.id}/activate"

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 'active', json['status']
    scenario.reload
    assert_equal 'active', scenario.status
  end

  test 'POST /motor/scenarios/:id/activate deactivates other active scenarios' do
    old_active = FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'Old Active', status: :active
    )
    new_scenario = FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'New Active', status: :draft
    )

    post "/motor/scenarios/#{new_scenario.id}/activate"

    assert_response :success
    old_active.reload
    new_scenario.reload
    assert_equal 'draft', old_active.status
    assert_equal 'active', new_scenario.status
  end

  test 'POST /motor/scenarios/:id/activate creates audit log' do
    scenario = FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'Audited Activate', status: :draft
    )

    post "/motor/scenarios/#{scenario.id}/activate"

    assert_response :success
    log = FotonProceduralMotor::AuditLog.where(event: 'scenario.activated').last
    assert log.present?
    assert_equal scenario.id, log.scenario_id
  end

  # ─── ARCHIVE ──────────────────────────────────────────────────────────────

  test 'POST /motor/scenarios/:id/archive archives scenario' do
    scenario = FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'Archive Me', status: :active
    )

    post "/motor/scenarios/#{scenario.id}/archive"

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 'archived', json['status']
    scenario.reload
    assert_equal 'archived', scenario.status
  end

  # ─── BRANCH ───────────────────────────────────────────────────────────────

  test 'POST /motor/scenarios/:id/branch creates derived scenario' do
    scenario = FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'Original', status: :active,
      budget_baseline: 250_000.00
    )

    issue = Issue.create!(
      subject: 'Branch Issue',
      project: @project,
      tracker: @tracker,
      status: @open_status,
      author: @author
    )
    FotonProceduralMotor::IssueMetadata.create!(
      issue_id: issue.id, scenario: scenario, pm_state: :approved
    )

    assert_difference 'FotonProceduralMotor::Scenario.count', 1 do
      post "/motor/scenarios/#{scenario.id}/branch", params: {
        name: 'Original (Branch)'
      }
    end

    assert_response :created
    json = JSON.parse(response.body)
    assert_equal 'Original (Branch)', json['name']
    assert_equal 'draft', json['status']
    assert json['budget_baseline'].to_f > 0

    new_scenario = FotonProceduralMotor::Scenario.last
    assert_equal 1, new_scenario.issue_metadata.count
  end

  test 'POST /motor/scenarios/:id/branch creates audit log with from_scenario_id' do
    scenario = FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'Audit Branch', status: :active
    )

    post "/motor/scenarios/#{scenario.id}/branch", params: {
      name: 'Audit Branch (B)'
    }

    assert_response :created
    log = FotonProceduralMotor::AuditLog.where(event: 'scenario.branched').last
    assert log.present?
    data = JSON.parse(log.data)
    assert_equal scenario.id, data['from_scenario_id']
  end

  test 'POST /motor/scenarios/:id/branch with default name' do
    scenario = FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'Default Name', status: :active
    )

    post "/motor/scenarios/#{scenario.id}/branch"

    assert_response :created
    json = JSON.parse(response.body)
    assert json['name'].include?('Default Name')
    assert json['name'].include?('Branch')
  end
end
