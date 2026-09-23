# frozen_string_literal: true

require_relative '../test_helper'

class WebhookDlqTest < ActiveSupport::TestCase
  # ─── VALIDATIONS ───────────────────────────────────────────────────────────

  test 'validates event presence' do
    dlq = FotonProceduralMotor::WebhookDlq.new(error_message: 'err', target_url: 'http://x')
    assert_not dlq.valid?
    assert_includes dlq.errors[:event], 'cannot be blank'
  end

  test 'validates error_message presence' do
    dlq = FotonProceduralMotor::WebhookDlq.new(event: 'test', target_url: 'http://x')
    assert_not dlq.valid?
    assert_includes dlq.errors[:error_message], 'cannot be blank'
  end

  test 'validates target_url presence' do
    dlq = FotonProceduralMotor::WebhookDlq.new(event: 'test', error_message: 'err')
    assert_not dlq.valid?
    assert_includes dlq.errors[:target_url], 'cannot be blank'
  end

  # ─── enqueue! ──────────────────────────────────────────────────────────────

  test 'enqueue! creates DLQ entry' do
    assert_difference 'FotonProceduralMotor::WebhookDlq.count', 1 do
      FotonProceduralMotor::WebhookDlq.enqueue!(
        event: 'issue.approved',
        issue_id: 42,
        payload: { test: true },
        error_message: 'Connection refused',
        target_url: 'http://webhook.test'
      )
    end

    dlq = FotonProceduralMotor::WebhookDlq.last
    assert_equal 'issue.approved', dlq.event
    assert_equal 42, dlq.issue_id
    assert_not dlq.processed
  end

  test 'enqueue! serializes payload to JSON' do
    FotonProceduralMotor::WebhookDlq.enqueue!(
      event: 'test', issue_id: 1, payload: { key: 'value' },
      error_message: 'err', target_url: 'http://x'
    )

    dlq = FotonProceduralMotor::WebhookDlq.last
    parsed = JSON.parse(dlq.payload)
    assert_equal 'value', parsed['key']
  end

  # ─── mark_processed! ───────────────────────────────────────────────────────

  test 'mark_processed! sets processed to true' do
    dlq = FotonProceduralMotor::WebhookDlq.create!(
      event: 'test', issue_id: 1, payload: '{}',
      error_message: 'err', target_url: 'http://x', processed: false
    )

    dlq.mark_processed!
    dlq.reload
    assert dlq.processed
    assert_not_nil dlq.processed_at
  end

  # ─── retryable? ────────────────────────────────────────────────────────────

  test 'retryable? returns true when not processed and recent' do
    dlq = FotonProceduralMotor::WebhookDlq.create!(
      event: 'test', issue_id: 1, payload: '{}',
      error_message: 'err', target_url: 'http://x',
      processed: false, created_at: 1.hour.ago
    )
    assert dlq.retryable?
  end

  test 'retryable? returns false when processed' do
    dlq = FotonProceduralMotor::WebhookDlq.create!(
      event: 'test', issue_id: 1, payload: '{}',
      error_message: 'err', target_url: 'http://x',
      processed: true, processed_at: Time.current, created_at: 1.hour.ago
    )
    assert_not dlq.retryable?
  end

  test 'retryable? returns false when older than 24 hours' do
    dlq = FotonProceduralMotor::WebhookDlq.create!(
      event: 'test', issue_id: 1, payload: '{}',
      error_message: 'err', target_url: 'http://x',
      processed: false, created_at: 25.hours.ago
    )
    assert_not dlq.retryable?
  end

  # ─── SCOPES ────────────────────────────────────────────────────────────────

  test 'pending scope returns unprocessed entries' do
    FotonProceduralMotor::WebhookDlq.create!(event: 'a', payload: '{}', error_message: 'e', target_url: 'http://x', processed: false)
    FotonProceduralMotor::WebhookDlq.create!(event: 'b', payload: '{}', error_message: 'e', target_url: 'http://x', processed: true)

    assert_equal 1, FotonProceduralMotor::WebhookDlq.pending.count
  end

  test 'by_event scope filters by event' do
    FotonProceduralMotor::WebhookDlq.create!(event: 'issue.approved', payload: '{}', error_message: 'e', target_url: 'http://x')
    FotonProceduralMotor::WebhookDlq.create!(event: 'issue.rejected', payload: '{}', error_message: 'e', target_url: 'http://x')

    assert_equal 1, FotonProceduralMotor::WebhookDlq.by_event('issue.approved').count
  end
end
