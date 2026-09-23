# frozen_string_literal: true

require_relative '../test_helper'

class GateLogTest < ActiveSupport::TestCase
  def setup
    FotonProceduralMotor::Setup.auto_install!
    @project = Project.find_or_create_by(identifier: 'gate-log-test') { |p| p.name = 'Gate Log Test' }
    @tracker = Tracker.find_by(name: 'Atividade')
    @project.trackers << @tracker unless @project.trackers.include?(@tracker)
    @open_status = IssueStatus.find_by(name: 'Nova') || IssueStatus.first
    @author = User.find_by(login: 'admin') || User.first
    # Cleanup from previous runs
    FotonProceduralMotor::GateLog.delete_all
  end

  # ─── VALIDATIONS ───────────────────────────────────────────────────────────

  test 'validates gate_name inclusion' do
    issue = Issue.create!(subject: 'GL test', project: @project, tracker: @tracker, status: @open_status, author: @author)
    log = FotonProceduralMotor::GateLog.new(issue: issue, gate_name: 'INVALID', result: 'PASS', checked_at: Time.current)
    assert_not log.valid?
    assert_includes log.errors[:gate_name], 'is not included in the list'
  end

  test 'validates result inclusion' do
    issue = Issue.create!(subject: 'GL test', project: @project, tracker: @tracker, status: @open_status, author: @author)
    log = FotonProceduralMotor::GateLog.new(issue: issue, gate_name: 'G1', result: 'INVALID', checked_at: Time.current)
    assert_not log.valid?
    assert_includes log.errors[:result], 'is not included in the list'
  end

  test 'validates all GATE_NAMES are accepted' do
    issue = Issue.create!(subject: 'GL test', project: @project, tracker: @tracker, status: @open_status, author: @author)
    FotonProceduralMotor::GATE_NAMES.each do |gate_name|
      log = FotonProceduralMotor::GateLog.new(issue: issue, gate_name: gate_name, result: 'PASS', checked_at: Time.current)
      assert log.valid?, "GateLog should be valid for gate_name: #{gate_name}"
    end
  end

  test 'validates all result values are accepted' do
    issue = Issue.create!(subject: 'GL test', project: @project, tracker: @tracker, status: @open_status, author: @author)
    %w[PASS FAIL WARN].each do |result|
      log = FotonProceduralMotor::GateLog.new(issue: issue, gate_name: 'G1', result: result, checked_at: Time.current)
      assert log.valid?, "GateLog should be valid for result: #{result}"
    end
  end

  # ─── ASSOCIATIONS ──────────────────────────────────────────────────────────

  test 'belongs_to issue' do
    issue = Issue.create!(subject: 'GL test', project: @project, tracker: @tracker, status: @open_status, author: @author)
    log = FotonProceduralMotor::GateLog.create!(issue: issue, gate_name: 'G1', result: 'PASS', checked_at: Time.current)
    assert_equal issue.id, log.issue_id
  end

  test 'belongs_to scenario is optional' do
    issue = Issue.create!(subject: 'GL test', project: @project, tracker: @tracker, status: @open_status, author: @author)
    log = FotonProceduralMotor::GateLog.create!(issue: issue, gate_name: 'G1', result: 'PASS', checked_at: Time.current)
    assert_nil log.scenario_id
  end

  # ─── SCOPES ────────────────────────────────────────────────────────────────

  test 'by_gate scope filters by gate_name' do
    issue = Issue.create!(subject: 'GL scope', project: @project, tracker: @tracker, status: @open_status, author: @author)
    FotonProceduralMotor::GateLog.create!(issue: issue, gate_name: 'G1', result: 'PASS', checked_at: Time.current)
    FotonProceduralMotor::GateLog.create!(issue: issue, gate_name: 'G2', result: 'FAIL', checked_at: Time.current)

    g1_logs = FotonProceduralMotor::GateLog.by_gate('G1')
    assert_equal 1, g1_logs.count
    assert_equal 'G1', g1_logs.first.gate_name
  end

  test 'failed scope returns only FAIL results' do
    issue = Issue.create!(subject: 'GL scope', project: @project, tracker: @tracker, status: @open_status, author: @author)
    FotonProceduralMotor::GateLog.create!(issue: issue, gate_name: 'G1', result: 'PASS', checked_at: Time.current)
    FotonProceduralMotor::GateLog.create!(issue: issue, gate_name: 'G2', result: 'FAIL', checked_at: Time.current)
    FotonProceduralMotor::GateLog.create!(issue: issue, gate_name: 'G3', result: 'WARN', checked_at: Time.current)

    failed = FotonProceduralMotor::GateLog.failed
    assert_equal 1, failed.count
    assert_equal 'G2', failed.first.gate_name
  end

  test 'latest scope orders by checked_at desc' do
    issue = Issue.create!(subject: 'GL scope', project: @project, tracker: @tracker, status: @open_status, author: @author)
    FotonProceduralMotor::GateLog.create!(issue: issue, gate_name: 'G1', result: 'PASS', checked_at: 2.hours.ago)
    FotonProceduralMotor::GateLog.create!(issue: issue, gate_name: 'G1', result: 'FAIL', checked_at: Time.current)

    latest = FotonProceduralMotor::GateLog.latest.first
    assert_equal 'FAIL', latest.result
  end

  test 'by_scenario scope filters by scenario_id' do
    scenario = FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'GL Scenario', status: :active
    )
    issue = Issue.create!(subject: 'GL scope', project: @project, tracker: @tracker, status: @open_status, author: @author)
    FotonProceduralMotor::GateLog.create!(issue: issue, scenario: scenario, gate_name: 'G1', result: 'PASS', checked_at: Time.current)
    FotonProceduralMotor::GateLog.create!(issue: issue, gate_name: 'G2', result: 'FAIL', checked_at: Time.current)

    scenario_logs = FotonProceduralMotor::GateLog.by_scenario(scenario.id)
    assert_equal 1, scenario_logs.count
  end

  # ─── INSTANCE METHODS ──────────────────────────────────────────────────────

  test 'failed? returns true when result is FAIL' do
    issue = Issue.create!(subject: 'GL method', project: @project, tracker: @tracker, status: @open_status, author: @author)
    log = FotonProceduralMotor::GateLog.create!(issue: issue, gate_name: 'G1', result: 'FAIL', checked_at: Time.current)
    assert log.failed?
  end

  test 'failed? returns false when result is PASS' do
    issue = Issue.create!(subject: 'GL method', project: @project, tracker: @tracker, status: @open_status, author: @author)
    log = FotonProceduralMotor::GateLog.create!(issue: issue, gate_name: 'G1', result: 'PASS', checked_at: Time.current)
    assert_not log.failed?
  end

  test 'failed? returns false when result is WARN' do
    issue = Issue.create!(subject: 'GL method', project: @project, tracker: @tracker, status: @open_status, author: @author)
    log = FotonProceduralMotor::GateLog.create!(issue: issue, gate_name: 'G1', result: 'WARN', checked_at: Time.current)
    assert_not log.failed?
  end
end
