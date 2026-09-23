# frozen_string_literal: true

require_relative '../test_helper'

class DashboardControllerTest < ActionDispatch::IntegrationTest
  include Redmine::I18n

  def setup
    FotonProceduralMotor::Setup.auto_install!
    User.current = User.find_by(login: 'admin') || User.first
    @project = Project.find_or_create_by(identifier: 'dashboard-test') { |p| p.name = 'Dashboard Test' }
    @tracker = Tracker.find_by(name: 'Atividade')
    @project.trackers << @tracker unless @project.trackers.include?(@tracker)
    @open_status = IssueStatus.find_by(name: 'Nova') || IssueStatus.first
    @author = User.find_by(login: 'admin') || User.first
    # Clean up from previous test runs
    FotonProceduralMotor::Scenario.where(project_id: @project.id).destroy_all
    FotonProceduralMotor::GateLog.delete_all
    FotonProceduralMotor::IssueMetadata.delete_all
    Issue.where(project_id: @project.id).delete_all
  end

  # ─── GLOBAL DASHBOARD ─────────────────────────────────────────────────────

  test 'GET /motor/dashboard returns global dashboard when no params' do
    get '/motor/dashboard'

    assert_response :success
    json = JSON.parse(response.body)
    assert json.key?('total_scenarios')
    assert json.key?('total_issues')
    assert json.key?('pending_approval')
    assert json.key?('recent_gates')
  end

  test 'GET /motor/dashboard global includes recent gate logs' do
    issue = Issue.create!(
      subject: 'Dashboard Gate Issue',
      project: @project,
      tracker: @tracker,
      status: @open_status,
      author: @author
    )
    scenario = FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'Gate Scenario', status: :active
    )
    FotonProceduralMotor::GateLog.create!(
      issue: issue,
      scenario: scenario,
      gate_name: 'G1',
      result: 'PASS',
      reason: nil,
      checked_at: Time.current
    )

    get '/motor/dashboard'

    assert_response :success
    json = JSON.parse(response.body)
    assert json['recent_gates'].length >= 1
    gate = json['recent_gates'].first
    assert_equal 'G1', gate['gate']
    assert_equal 'PASS', gate['result']
    assert_equal issue.id, gate['issue_id']
  end

  test 'GET /motor/dashboard global counts pending_approval metadata' do
    issue1 = Issue.create!(
      subject: 'Pending 1', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    issue2 = Issue.create!(
      subject: 'Pending 2', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    FotonProceduralMotor::IssueMetadata.create!(
      issue_id: issue1.id, pm_state: :pending_approval
    )
    FotonProceduralMotor::IssueMetadata.create!(
      issue_id: issue2.id, pm_state: :approved
    )

    get '/motor/dashboard'

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 1, json['pending_approval']
  end

  # ─── PROJECT DASHBOARD ────────────────────────────────────────────────────

  test 'GET /motor/dashboard?project_id=X returns project dashboard' do
    get "/motor/dashboard?project_id=#{@project.id}"

    assert_response :success
    json = JSON.parse(response.body)
    assert json.key?('active_scenario')
    assert json.key?('scenarios_count')
    assert json.key?('total_issues')
  end

  test 'GET /motor/dashboard?project_id=X returns active scenario when exists' do
    scenario = FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'Active', status: :active
    )

    get "/motor/dashboard?project_id=#{@project.id}"

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal scenario.id, json['active_scenario']['id']
    assert_equal 'Active', json['active_scenario']['name']
  end

  test 'GET /motor/dashboard?project_id=X returns null active_scenario when none active' do
    get "/motor/dashboard?project_id=#{@project.id}"

    assert_response :success
    json = JSON.parse(response.body)
    assert_nil json['active_scenario']
  end

  test 'GET /motor/dashboard?project_id=X counts issues via metadata' do
    issue = Issue.create!(
      subject: 'Counted Issue', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    FotonProceduralMotor::IssueMetadata.create!(
      issue_id: issue.id, pm_state: :approved
    )

    get "/motor/dashboard?project_id=#{@project.id}"

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 1, json['total_issues']
  end

  test 'GET /motor/dashboard?project_id=X counts scenarios' do
    FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'S1', status: :draft
    )
    FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'S2', status: :active
    )

    get "/motor/dashboard?project_id=#{@project.id}"

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 2, json['scenarios_count']
  end

  # ─── SCENARIO DASHBOARD ───────────────────────────────────────────────────

  test 'GET /motor/dashboard?scenario_id=X returns scenario dashboard' do
    scenario = FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'Dash Scenario', status: :active
    )

    get "/motor/dashboard?scenario_id=#{scenario.id}"

    assert_response :success
    json = JSON.parse(response.body)
    assert json.key?('scenario')
    assert json.key?('stats')
    assert json.key?('pending_approval')
    assert json.key?('executing')
    assert json.key?('gates_summary')
    assert_equal scenario.id, json['scenario']['id']
    assert_equal 'Dash Scenario', json['scenario']['name']
  end

  test 'GET /motor/dashboard?scenario_id=X includes stats by_state and by_tracker' do
    scenario = FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'Stats Scenario', status: :active
    )
    issue = Issue.create!(
      subject: 'Stats Issue', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    FotonProceduralMotor::IssueMetadata.create!(
      issue_id: issue.id, scenario: scenario, pm_state: :executing
    )

    get "/motor/dashboard?scenario_id=#{scenario.id}"

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 1, json['stats']['total']
    assert_equal 1, json['executing']
    assert json['stats']['by_state'].key?('executing')
  end

  test 'GET /motor/dashboard?scenario_id=X returns gates_summary for all 6 gates' do
    scenario = FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'Gates Scenario', status: :active
    )

    get "/motor/dashboard?scenario_id=#{scenario.id}"

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 6, json['gates_summary'].length
    gate_names = json['gates_summary'].map { |g| g['gate'] }
    assert_includes gate_names, 'G1'
    assert_includes gate_names, 'G6'
    json['gates_summary'].each do |g|
      assert_equal 'PENDING', g['result']
    end
  end

  test 'GET /motor/dashboard?scenario_id=X shows latest gate result per gate' do
    scenario = FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'Gate Results', status: :active
    )
    issue = Issue.create!(
      subject: 'Gate Issue', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    FotonProceduralMotor::GateLog.create!(
      issue: issue, scenario: scenario, gate_name: 'G1', result: 'PASS',
      reason: nil, checked_at: 1.hour.ago
    )
    FotonProceduralMotor::GateLog.create!(
      issue: issue, scenario: scenario, gate_name: 'G1', result: 'FAIL',
      reason: 'Blocked', checked_at: Time.current
    )

    get "/motor/dashboard?scenario_id=#{scenario.id}"

    assert_response :success
    json = JSON.parse(response.body)
    g1 = json['gates_summary'].find { |g| g['gate'] == 'G1' }
    assert_equal 'FAIL', g1['result']
  end
end
