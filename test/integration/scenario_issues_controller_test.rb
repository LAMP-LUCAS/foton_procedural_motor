# frozen_string_literal: true

require_relative '../test_helper'

class ScenarioIssuesControllerTest < ActionDispatch::IntegrationTest
  include Redmine::I18n

  def setup
    FotonProceduralMotor::Setup.auto_install!
    User.current = User.find_by(login: 'admin') || User.first
    @project = Project.find_or_create_by(identifier: 'scenario-issues-test') { |p| p.name = 'Scenario Issues Test' }
    @tracker = Tracker.find_by(name: 'Atividade')
    @project.trackers << @tracker unless @project.trackers.include?(@tracker)
    @open_status = IssueStatus.find_by(name: 'Nova') || IssueStatus.first
    @author = User.find_by(login: 'admin') || User.first

    FotonProceduralMotor::GateLog.delete_all
    FotonProceduralMotor::IssueMetadata.delete_all
    FotonProceduralMotor::Scenario.where(project_id: @project.id).delete_all

    @scenario = FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'Linked Scenario', status: :active
    )
    @issue = Issue.create!(
      subject: 'Linked Issue', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
  end

  # ─── INDEX ────────────────────────────────────────────────────────────────

  test 'GET /motor/scenarios/:id/issues returns attached issues' do
    FotonProceduralMotor::IssueMetadata.create!(
      issue_id: @issue.id, scenario: @scenario, pm_state: :approved
    )

    get "/motor/scenarios/#{@scenario.id}/issues"

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 1, json.length
    assert_equal @issue.id, json.first['issue_id']
    assert_equal 'approved', json.first['pm_state']
  end

  test 'GET /motor/scenarios/:id/issues returns empty array when no issues attached' do
    get "/motor/scenarios/#{@scenario.id}/issues"

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal [], json
  end

  test 'GET /motor/scenarios/:id/issues includes subject and tracker name' do
    FotonProceduralMotor::IssueMetadata.create!(
      issue_id: @issue.id, scenario: @scenario, pm_state: :draft
    )

    get "/motor/scenarios/#{@scenario.id}/issues"

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 'Linked Issue', json.first['subject']
    assert_equal 'Atividade', json.first['tracker']
  end

  # ─── AUTH ──────────────────────────────────────────────────────────────────

  test 'GET /motor/scenarios/:id/issues without auth returns 401' do
    get "/motor/scenarios/#{@scenario.id}/issues", headers: { 'Authorization' => 'Bearer invalid' }

    assert_response :unauthorized
  end
end
