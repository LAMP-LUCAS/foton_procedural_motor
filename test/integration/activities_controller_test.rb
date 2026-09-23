# frozen_string_literal: true

require_relative '../test_helper'

class ActivitiesControllerTest < ActionDispatch::IntegrationTest
  include Redmine::I18n

  def setup
    FotonProceduralMotor::Setup.auto_install!
    User.current = User.find_by(login: 'admin') || User.first
    @project = Project.create!(name: 'Activity Test', identifier: 'activity-test')
    @tracker = Tracker.find_by(name: 'Atividade')
    @project.trackers << @tracker unless @project.trackers.include?(@tracker)
    @open_status = IssueStatus.find_by(name: 'Nova') || IssueStatus.first
    @author = User.find_by(login: 'admin') || User.first
  end

  test 'GET /motor/activities/:id returns activity with custom fields' do
    issue = Issue.create!(
      subject: 'Fundação - Bloco A',
      project: @project,
      tracker: @tracker,
      status: @open_status,
      author: @author
    )

    FotonProceduralMotor::IssueMetadata.create!(
      issue_id: issue.id,
      pm_state: :approved
    )

    get "/motor/activities/#{issue.id}"

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal issue.id, json['id']
    assert_equal 'Fundação - Bloco A', json['subject']
    assert_equal 'Atividade', json['tracker']
    assert_equal @project.id, json['project_id']
    assert json.key?('custom_fields')
    assert json.key?('relations')
  end

  test 'GET /motor/activities/:id returns 404 for non-existent issue' do
    get '/motor/activities/999999'

    assert_response :not_found
    json = JSON.parse(response.body)
    assert json['error'].include?('não encontrada')
  end

  test 'POST /motor/activities creates activity with valid params' do
    assert_difference 'Issue.count', 1 do
      post '/motor/activities', params: {
        subject: 'Alvenaria - Bloco A',
        project_id: @project.id,
        tracker_name: 'Atividade',
        description: 'Teste de criação',
        custom_fields: {
          'percentual_executado' => '50.0',
          'custo_incorrido' => '10000.00'
        }
      }
    end

    assert_response :created
    json = JSON.parse(response.body)
    assert_equal 'Alvenaria - Bloco A', json['subject']
    assert_equal @project.id, json['project_id']
    assert json['id'].positive?
  end

  test 'POST /motor/activities creates precedence relations' do
    predecessor = Issue.create!(
      subject: 'Predecessor',
      project: @project,
      tracker: @tracker,
      status: @open_status,
      author: @author
    )

    assert_difference 'Issue.count', 1 do
      post '/motor/activities', params: {
        subject: 'Successor',
        project_id: @project.id,
        tracker_name: 'Atividade',
        precedencia_ids: predecessor.id.to_s
      }
    end

    assert_response :created
    successor = Issue.last
    assert successor.relations_to.exists?(issue_from: predecessor)
  end

  test 'POST /motor/activities returns error for invalid tracker' do
    post '/motor/activities', params: {
      subject: 'Test',
      project_id: @project.id,
      tracker_name: 'Inexistente'
    }

    assert_response :unprocessable_entity
    json = JSON.parse(response.body)
    assert json['error'].include?('tracker_name')
  end

  test 'PUT /motor/activities/:id/progress updates progress fields' do
    issue = Issue.create!(
      subject: 'Progress Test',
      project: @project,
      tracker: @tracker,
      status: @open_status,
      author: @author
    )

    FotonProceduralMotor::IssueMetadata.create!(
      issue_id: issue.id,
      pm_state: :executing
    )

    put "/motor/activities/#{issue.id}/progress", params: {
      progress: {
        percentual_executado: 80.0,
        custo_incorrido: 56250.00
      }
    }

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal issue.id, json['id']
    assert_equal 80.0, json['percentual_executado']
    assert_equal 56250.00, json['custo_incorrido']
    assert json.key?('gates_passed')
  end

  test 'GET /motor/activities/:id/issues returns child issues' do
    parent = Issue.create!(
      subject: 'Parent',
      project: @project,
      tracker: @tracker,
      status: @open_status,
      author: @author
    )

    child = Issue.create!(
      subject: 'Child Issue',
      project: @project,
      tracker: @tracker,
      status: @open_status,
      author: @author,
      parent_issue_id: parent.id
    )

    FotonProceduralMotor::IssueMetadata.create!(
      issue_id: parent.id,
      pm_state: :approved
    )

    get "/motor/activities/#{parent.id}/issues"

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal parent.id, json['activity_id']
    assert json['issues'].length >= 1
    assert_equal child.id, json['issues'].first['id']
  end
end
