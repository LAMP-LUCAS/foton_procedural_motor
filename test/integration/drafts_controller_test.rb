# frozen_string_literal: true

require_relative '../test_helper'

class DraftsControllerTest < ActionDispatch::IntegrationTest
  include Redmine::I18n

  def setup
    FotonProceduralMotor::Setup.auto_install!
    User.current = User.find_by(login: 'admin') || User.first
    @project = Project.create!(name: 'Draft Test', identifier: 'draft-test')
    @tracker = Tracker.find_by(name: 'Atividade')
    @project.trackers << @tracker unless @project.trackers.include?(@tracker)
    @open_status = IssueStatus.find_by(name: 'Nova') || IssueStatus.first
    @author = User.find_by(login: 'admin') || User.first
  end

  test 'POST /motor/drafts creates draft with pending_approval state' do
    assert_difference 'Issue.count', 1 do
      post '/motor/drafts', params: {
        draft: {
          project_id: @project.id,
          tracker_name: 'Atividade',
          subject: 'Impermeabilização - Cobertura',
          custom_fields: {
            'codigo_sinapi' => '91234/1',
            'uf' => 'SP',
            'unidade' => 'm²',
            'quantidade' => '500.0'
          },
          source: 'mundoaec_import',
          source_id: 'MAEC-789',
          confidence_score: 0.87
        }
      }
    end

    assert_response :created
    json = JSON.parse(response.body)
    assert json['draft_id'].start_with?('d-')
    assert_equal 'PENDING_APPROVAL', json['status']
    assert_equal 0.87, json['confidence_score']
    assert json['issue_id'].positive?
  end

  test 'POST /motor/drafts returns error for invalid project' do
    post '/motor/drafts', params: {
      draft: {
        project_id: 999999,
        subject: 'Test'
      }
    }

    assert_response :unprocessable_entity
  end

  test 'PUT /motor/drafts/:id/approve converts draft to approved' do
    issue = Issue.create!(
      subject: 'Draft Issue',
      project: @project,
      tracker: @tracker,
      status: @open_status,
      author: @author
    )

    metadata = FotonProceduralMotor::IssueMetadata.create!(
      issue_id: issue.id,
      pm_state: :pending_approval
    )

    draft_id = "d-#{issue.id}"

    put "/motor/drafts/#{draft_id}/approve", params: {
      approval: {
        actor_id: @author.id,
        comment: 'Aprovado pelo engenheiro responsável',
        overrides: {
          'quantidade' => '520.0'
        }
      }
    }

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal draft_id, json['draft_id']
    assert_equal issue.id, json['issue_id']
    assert_equal 'APPROVED', json['status']
    assert json.key?('approved_by')

    metadata.reload
    assert_equal 'approved', metadata.pm_state
  end

  test 'PUT /motor/drafts/:id/approve returns 404 for non-existent draft' do
    put '/motor/drafts/d-999999/approve'

    assert_response :not_found
    json = JSON.parse(response.body)
    assert json['error'].include?('not found')
  end
end
