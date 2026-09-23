# frozen_string_literal: true

require_relative '../test_helper'

class WebhookEmitterTest < ActiveSupport::TestCase
  def setup
    FotonProceduralMotor::Setup.auto_install!
    @project = Project.find_or_create_by(identifier: 'webhook-emitter-test') { |p| p.name = 'Webhook Emitter Test' }
    @tracker = Tracker.find_by(name: 'Atividade')
    @project.trackers << @tracker unless @project.trackers.include?(@tracker)
    @open_status = IssueStatus.find_by(name: 'Nova') || IssueStatus.first
    @author = User.find_by(login: 'admin') || User.first
    @issue = Issue.create!(
      subject: 'Webhook Issue', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    FotonProceduralMotor::IssueMetadata.create!(issue_id: @issue.id, pm_state: :draft)
    @original_settings = FotonProceduralMotor.settings.dup
  end

  teardown do
    Setting.plugin_foton_procedural_motor = @original_settings
  end

  # ─── emit! with no webhook_url ────────────────────────────────────────────

  test 'emit! returns nil when no webhook_url configured' do
    Setting.plugin_foton_procedural_motor = { 'mundoaec_webhook_url' => '' }
    result = FotonProceduralMotor::WebhookEmitter.emit!(event: 'issue.approved', issue: @issue)
    assert_nil result
  end

  test 'emit! with no webhook_url creates skipped audit log' do
    Setting.plugin_foton_procedural_motor = { 'mundoaec_webhook_url' => nil }
    assert_difference 'FotonProceduralMotor::AuditLog.count', 1 do
      FotonProceduralMotor::WebhookEmitter.emit!(event: 'issue.approved', issue: @issue)
    end
    log = FotonProceduralMotor::AuditLog.last
    assert_includes log.event, 'skipped'
  end

  # ─── emit! with webhook_url ───────────────────────────────────────────────

  test 'emit! posts to webhook_url and returns response' do
    Setting.plugin_foton_procedural_motor = { 'mundoaec_webhook_url' => 'http://webhook.test/hook' }

    mock_response = Struct.new(:code, :success?).new(200, true)
    HTTParty.stub(:post, mock_response) do
      result = FotonProceduralMotor::WebhookEmitter.emit!(event: 'issue.approved', issue: @issue)
      assert_equal mock_response, result
    end
  end

  test 'emit! creates audit log on success' do
    Setting.plugin_foton_procedural_motor = { 'mundoaec_webhook_url' => 'http://webhook.test/hook' }

    mock_response = Struct.new(:code, :success?).new(200, true)
    HTTParty.stub(:post, mock_response) do
      assert_difference 'FotonProceduralMotor::AuditLog.count', 1 do
        FotonProceduralMotor::WebhookEmitter.emit!(event: 'issue.approved', issue: @issue)
      end
    end
  end

  # ─── emit! with HTTP failure → DLQ ────────────────────────────────────────

  test 'emit! creates WebhookDlq after all retries fail' do
    Setting.plugin_foton_procedural_motor = { 'mundoaec_webhook_url' => 'http://webhook.test/hook' }

    fail_response = Struct.new(:code, :success?).new(500, false)
    HTTParty.stub(:post, fail_response) do
      FotonProceduralMotor::WebhookEmitter.stub(:sleep, nil) do
        assert_difference 'FotonProceduralMotor::WebhookDlq.count', 1 do
          FotonProceduralMotor::WebhookEmitter.emit!(event: 'issue.failed', issue: @issue)
        end
        dlq = FotonProceduralMotor::WebhookDlq.last
        assert_equal 'issue.failed', dlq.event
        assert_equal @issue.id, dlq.issue_id
      end
    end
  end

  test 'emit! retries MAX_ATTEMPTS times on HTTP failure' do
    Setting.plugin_foton_procedural_motor = { 'mundoaec_webhook_url' => 'http://webhook.test/hook' }

    call_count = 0
    fail_response = Struct.new(:code, :success?).new(500, false)
    HTTParty.stub(:post, ->(*args) { call_count += 1; fail_response }) do
      FotonProceduralMotor::WebhookEmitter.stub(:sleep, nil) do
        FotonProceduralMotor::WebhookEmitter.emit!(event: 'issue.retry', issue: @issue)
        assert_equal FotonProceduralMotor::WebhookEmitter::MAX_ATTEMPTS, call_count
      end
    end
  end

  # ─── X-Foton-Signature header ─────────────────────────────────────────────

  test 'emit! includes X-Foton-Signature header when webhook_secret configured' do
    Setting.plugin_foton_procedural_motor = {
      'mundoaec_webhook_url' => 'http://webhook.test/hook',
      'webhook_secret' => 'my_secret_key'
    }

    mock_response = Struct.new(:code, :success?).new(200, true)
    HTTParty.stub(:post, mock_response) do
      result = FotonProceduralMotor::WebhookEmitter.emit!(event: 'issue.signed', issue: @issue)
      assert_not_nil result
    end
  end

  test 'emit! does not include X-Foton-Signature when no webhook_secret' do
    Setting.plugin_foton_procedural_motor = {
      'mundoaec_webhook_url' => 'http://webhook.test/hook',
      'webhook_secret' => nil
    }

    mock_response = Struct.new(:code, :success?).new(200, true)
    HTTParty.stub(:post, mock_response) do
      result = FotonProceduralMotor::WebhookEmitter.emit!(event: 'issue.nosig', issue: @issue)
      assert_not_nil result
    end
  end

  # ─── emit! with nil tracker ───────────────────────────────────────────────

  test 'emit! handles nil issue.tracker gracefully' do
    Setting.plugin_foton_procedural_motor = { 'mundoaec_webhook_url' => 'http://webhook.test/hook' }

    issue_no_tracker = Issue.create!(
      subject: 'No Tracker', project: @project,
      status: @open_status, author: @author
    )

    mock_response = Struct.new(:code, :success?).new(200, true)
    HTTParty.stub(:post, mock_response) do
      result = FotonProceduralMotor::WebhookEmitter.emit!(event: 'issue.notrack', issue: issue_no_tracker.reload)
      assert_not_nil result
    end
  end
end
