# frozen_string_literal: true

require_relative '../test_helper'

class ApiKeyAuthTest < ActionDispatch::IntegrationTest
  include FotonProceduralMotor::ApiKeyAuth

  def setup
    FotonProceduralMotor::Setup.auto_install!
    @user = User.find_by(login: 'admin') || User.first
    @api_key = @user.api_keys.first_or_create!(user: @user, key: SecureRandom.hex(16), action: 'webservice')
  end

  # ─── API Key present ────────────────────────────────────────────────────

  test 'GET /motor/dashboard with valid API key returns 200' do
    get '/motor/dashboard', headers: { 'X-Redmine-API-Key' => @api_key.key }
    assert_response :success
  end

  test 'GET /motor/dashboard with invalid API key returns 401' do
    get '/motor/dashboard', headers: { 'X-Redmine-API-Key' => 'invalid-key-12345' }
    assert_response :unauthorized
    json = JSON.parse(response.body)
    assert_equal 'Invalid API key', json['error']
  end

  # ─── No API key, session fallback ───────────────────────────────────────

  test 'GET /motor/dashboard without API key but with logged-in user returns 200' do
    # Simulate logged-in user via User.current (set in setup)
    User.current = @user
    get '/motor/dashboard'
    assert_response :success
  end

  test 'GET /motor/dashboard without API key and no logged-in user returns 401' do
    # Ensure no user is logged in
    User.current = User.anonymous
    get '/motor/dashboard'
    assert_response :unauthorized
    json = JSON.parse(response.body)
    assert_equal 'API key or login required', json['error']
  end

  # ─── Write endpoints ────────────────────────────────────────────────────

  test 'POST /motor/issues with valid API key allows write' do
    project = Project.find_or_create_by(identifier: 'auth-test') { |p| p.name = 'Auth Test' }
    tracker = Tracker.find_by(name: 'Atividade')
    project.trackers << tracker unless project.trackers.include?(tracker)

    assert_difference 'Issue.count', 1 do
      post '/motor/issues', params: {
        subject: 'Auth Test Issue',
        tracker_name: 'Atividade',
        project_id: project.id
      }, headers: { 'X-Redmine-API-Key' => @api_key.key }
    end

    assert_response :created
  end

  test 'POST /motor/issues without API key and no session returns 401' do
    User.current = User.anonymous

    assert_no_difference 'Issue.count' do
      post '/motor/issues', params: {
        subject: 'Should Fail',
        tracker_name: 'Atividade',
        project_id: 1
      }
    end

    assert_response :unauthorized
  end

  test 'POST /motor/issues without API key but with session allows write' do
    User.current = @user
    project = Project.find_or_create_by(identifier: 'auth-session-test') { |p| p.name = 'Auth Session Test' }
    tracker = Tracker.find_by(name: 'Atividade')
    project.trackers << tracker unless project.trackers.include?(tracker)

    assert_difference 'Issue.count', 1 do
      post '/motor/issues', params: {
        subject: 'Session Auth Issue',
        tracker_name: 'Atividade',
        project_id: project.id
      }
    end

    assert_response :created
  end

  # ─── Draft endpoints (B2: simplified draft_id) ─────────────────────────

  test 'POST /motor/drafts with valid API key creates draft with d-issue_id format' do
    project = Project.find_or_create_by(identifier: 'draft-auth-test') { |p| p.name = 'Draft Auth Test' }
    tracker = Tracker.find_by(name: 'Atividade')
    project.trackers << tracker unless project.trackers.include?(tracker)

    assert_difference ['Issue.count', 'FotonProceduralMotor::IssueMetadata.count'], 1 do
      post '/motor/drafts', params: {
        draft: {
          project_id: project.id,
          subject: 'Draft Auth Test',
          tracker_name: 'Atividade'
        }
      }, headers: { 'X-Redmine-API-Key' => @api_key.key }
    end

    assert_response :created
    json = JSON.parse(response.body)
    assert_match(/\Ad-\d+\z/, json['draft_id'], 'draft_id should be d-{issue_id}')
  end

  test 'PUT /motor/drafts/:id/approve with valid API key approves draft' do
    project = Project.find_or_create_by(identifier: 'draft-approve-test') { |p| p.name = 'Draft Approve Test' }
    tracker = Tracker.find_by(name: 'Atividade')
    project.trackers << tracker unless project.trackers.include?(tracker)

    # Create draft
    post '/motor/drafts', params: {
      draft: {
        project_id: project.id,
        subject: 'Approve Auth Test',
        tracker_name: 'Atividade'
      }
    }, headers: { 'X-Redmine-API-Key' => @api_key.key }

    assert_response :created
    draft_id = JSON.parse(response.body)['draft_id']

    # Approve draft
    put "/motor/drafts/#{draft_id}/approve", params: {
      approval: { comment: 'Approved via auth test' }
    }, headers: { 'X-Redmine-API-Key' => @api_key.key }

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal 'APPROVED', json['status']
  end
end
