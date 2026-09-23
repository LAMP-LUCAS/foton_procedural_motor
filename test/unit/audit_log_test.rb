# frozen_string_literal: true

require_relative '../test_helper'

class AuditLogTest < ActiveSupport::TestCase
  def setup
    FotonProceduralMotor::Setup.auto_install!
    @project = Project.find_or_create_by(identifier: 'audit-log-test') { |p| p.name = 'Audit Log Test' }
    @tracker = Tracker.find_by(name: 'Atividade')
    @project.trackers << @tracker unless @project.trackers.include?(@tracker)
    @open_status = IssueStatus.find_by(name: 'Nova') || IssueStatus.first
    @author = User.find_by(login: 'admin') || User.first
  end

  # ─── log! class method ─────────────────────────────────────────────────────

  test 'log! creates audit log with event' do
    issue = Issue.create!(subject: 'AL test', project: @project, tracker: @tracker, status: @open_status, author: @author)
    FotonProceduralMotor::AuditLog.log!(event: 'test.event', issue: issue, actor: @author)

    log = FotonProceduralMotor::AuditLog.last
    assert_equal 'test.event', log.event
    assert_equal issue.id, log.issue_id
    assert_equal @author.id, log.actor_id
  end

  test 'log! serializes data to JSON' do
    FotonProceduralMotor::AuditLog.log!(event: 'test', data: { key: 'value', num: 42 })

    log = FotonProceduralMotor::AuditLog.last
    parsed = JSON.parse(log.data)
    assert_equal 'value', parsed['key']
    assert_equal 42, parsed['num']
  end

  test 'log! handles nil data' do
    FotonProceduralMotor::AuditLog.log!(event: 'test')

    log = FotonProceduralMotor::AuditLog.last
    assert_equal '{}', log.data
  end

  test 'log! sets created_at' do
    FotonProceduralMotor::AuditLog.log!(event: 'test')

    log = FotonProceduralMotor::AuditLog.last
    assert_not_nil log.created_at
  end

  test 'log! with scenario' do
    scenario = FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'AL Scenario', status: :active
    )
    FotonProceduralMotor::AuditLog.log!(event: 'test', scenario: scenario)

    log = FotonProceduralMotor::AuditLog.last
    assert_equal scenario.id, log.scenario_id
  end

  # ─── SCOPES ────────────────────────────────────────────────────────────────

  test 'recent scope orders by created_at desc' do
    FotonProceduralMotor::AuditLog.log!(event: 'first')
    FotonProceduralMotor::AuditLog.log!(event: 'second')

    recent = FotonProceduralMotor::AuditLog.recent.first
    assert_equal 'second', recent.event
  end

  test 'by_event scope filters by event' do
    FotonProceduralMotor::AuditLog.log!(event: 'type_a')
    FotonProceduralMotor::AuditLog.log!(event: 'type_b')
    FotonProceduralMotor::AuditLog.log!(event: 'type_a')

    assert_equal 2, FotonProceduralMotor::AuditLog.by_event('type_a').count
  end

  # ─── ASSOCIATIONS ──────────────────────────────────────────────────────────

  test 'belongs_to issue is optional' do
    log = FotonProceduralMotor::AuditLog.log!(event: 'no.issue')
    assert_nil log.issue_id
  end

  test 'belongs_to scenario is optional' do
    log = FotonProceduralMotor::AuditLog.log!(event: 'no.scenario')
    assert_nil log.scenario_id
  end

  test 'belongs_to actor is optional' do
    log = FotonProceduralMotor::AuditLog.log!(event: 'no.actor')
    assert_nil log.actor_id
  end

  # ─── VALIDATIONS ───────────────────────────────────────────────────────────

  test 'validates event presence' do
    log = FotonProceduralMotor::AuditLog.new
    assert_not log.valid?
    assert_includes log.errors[:event], 'cannot be blank'
  end
end
