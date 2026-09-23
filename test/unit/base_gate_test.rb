# frozen_string_literal: true

require_relative '../test_helper'

class BaseGateTest < ActiveSupport::TestCase
  def setup
    FotonProceduralMotor::Setup.auto_install!
    @project = Project.find_or_create_by(identifier: 'base-gate-test') { |p| p.name = 'Base Gate Test' }
    @tracker = Tracker.find_by(name: 'Atividade')
    @project.trackers << @tracker unless @project.trackers.include?(@tracker)
    @open_status = IssueStatus.find_by(name: 'Nova') || IssueStatus.first
    @author = User.find_by(login: 'admin') || User.first
    @issue = Issue.create!(subject: 'Gate test', project: @project, tracker: @tracker, status: @open_status, author: @author)
    @metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: @issue.id, pm_state: :draft)
  end

  # ─── pass! ─────────────────────────────────────────────────────────────────

  test 'pass! sets result to PASS' do
    gate = FotonProceduralMotor::Gates::GateG1Precedencia.new(issue: @issue, metadata: @metadata)
    gate.pass!
    assert_equal 'PASS', gate.result
  end

  test 'pass! creates GateLog with PASS result' do
    gate = FotonProceduralMotor::Gates::GateG1Precedencia.new(issue: @issue, metadata: @metadata)

    assert_difference 'FotonProceduralMotor::GateLog.count', 1 do
      gate.pass!
    end

    log = FotonProceduralMotor::GateLog.last
    assert_equal 'G1', log.gate_name
    assert_equal 'PASS', log.result
    assert_equal @issue.id, log.issue_id
  end

  # ─── fail! ─────────────────────────────────────────────────────────────────

  test 'fail! sets result to FAIL' do
    gate = FotonProceduralMotor::Gates::GateG1Precedencia.new(issue: @issue, metadata: @metadata)
    gate.fail!(reason: 'Test failure')
    assert_equal 'FAIL', gate.result
  end

  test 'fail! creates GateLog with reason' do
    gate = FotonProceduralMotor::Gates::GateG1Precedencia.new(issue: @issue, metadata: @metadata)

    assert_difference 'FotonProceduralMotor::GateLog.count', 1 do
      gate.fail!(reason: 'Predecessor not approved')
    end

    log = FotonProceduralMotor::GateLog.last
    assert_equal 'FAIL', log.result
    assert_equal 'Predecessor not approved', log.reason
  end

  # ─── warn! ─────────────────────────────────────────────────────────────────

  test 'warn! sets result to WARN' do
    gate = FotonProceduralMotor::Gates::GateG6ProtecaoIncc.new(issue: @issue, metadata: @metadata)
    gate.warn!(reason: 'INCC warning')
    assert_equal 'WARN', gate.result
  end

  test 'warn! creates GateLog with WARN result' do
    gate = FotonProceduralMotor::Gates::GateG6ProtecaoIncc.new(issue: @issue, metadata: @metadata)

    assert_difference 'FotonProceduralMotor::GateLog.count', 1 do
      gate.warn!(reason: 'No INCC clause')
    end

    log = FotonProceduralMotor::GateLog.last
    assert_equal 'WARN', log.result
    assert_equal 'No INCC clause', log.reason
  end

  # ─── gate_name ─────────────────────────────────────────────────────────────

  test 'gate_name returns GATE_NAME constant' do
    gate = FotonProceduralMotor::Gates::GateG1Precedencia.new(issue: @issue, metadata: @metadata)
    assert_equal 'G1', gate.gate_name
  end

  test 'gate_name returns correct name for each gate class' do
    [
      [FotonProceduralMotor::Gates::GateG1Precedencia, 'G1'],
      [FotonProceduralMotor::Gates::GateG2Orcamento, 'G2'],
      [FotonProceduralMotor::Gates::GateG3LimiteCenario, 'G3'],
      [FotonProceduralMotor::Gates::GateG4Ppc, 'G4'],
      [FotonProceduralMotor::Gates::GateG5ChangeOrder, 'G5'],
      [FotonProceduralMotor::Gates::GateG6ProtecaoIncc, 'G6'],
    ].each do |gate_class, expected_name|
      gate = gate_class.new(issue: @issue, metadata: @metadata)
      assert_equal expected_name, gate.gate_name, "Expected #{expected_name} for #{gate_class.name}"
    end
  end

  # ─── log_result! ───────────────────────────────────────────────────────────

  test 'log_result! includes scenario_id when scenario present' do
    scenario = FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'Gate Scenario', status: :active
    )
    gate = FotonProceduralMotor::Gates::GateG1Precedencia.new(issue: @issue, metadata: @metadata, scenario: scenario)
    gate.pass!

    log = FotonProceduralMotor::GateLog.last
    assert_equal scenario.id, log.scenario_id
  end

  test 'log_result! has nil scenario_id when no scenario' do
    gate = FotonProceduralMotor::Gates::GateG1Precedencia.new(issue: @issue, metadata: @metadata)
    gate.pass!

    log = FotonProceduralMotor::GateLog.last
    assert_nil log.scenario_id
  end

  test 'log_result! sets checked_at to current time' do
    before = Time.current
    gate = FotonProceduralMotor::Gates::GateG1Precedencia.new(issue: @issue, metadata: @metadata)
    gate.pass!
    after = Time.current

    log = FotonProceduralMotor::GateLog.last
    assert log.checked_at >= before
    assert log.checked_at <= after
  end

  # ─── evaluate raises NotImplementedError ────────────────────────────────────

  test 'BaseGate.evaluate raises NotImplementedError' do
    gate = FotonProceduralMotor::Gates::BaseGate.new(issue: @issue, metadata: @metadata)
    assert_raises(NotImplementedError) { gate.evaluate }
  end
end
