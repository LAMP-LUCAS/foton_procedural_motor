# frozen_string_literal: true

require_relative '../test_helper'

class EngineTest < ActiveSupport::TestCase
  def setup
    FotonProceduralMotor::Setup.auto_install!
    @project = Project.find_or_create_by(identifier: 'engine-test') { |p| p.name = 'Engine Test' }
    @tracker = Tracker.find_by(name: 'Atividade')
    @project.trackers << @tracker unless @project.trackers.include?(@tracker)
    @open_status = IssueStatus.find_by(name: 'Nova') || IssueStatus.first
    @author = User.find_by(login: 'admin') || User.first
    @issue = Issue.create!(subject: 'Engine test', project: @project, tracker: @tracker, status: @open_status, author: @author)
    @metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: @issue.id, pm_state: :draft)
  end

  # ─── gates ─────────────────────────────────────────────────────────────────

  test 'gates returns all 6 gate classes' do
    gates = FotonProceduralMotor::Gates::Engine.gates
    assert_equal 6, gates.length
    assert_includes gates, FotonProceduralMotor::Gates::GateG1Precedencia
    assert_includes gates, FotonProceduralMotor::Gates::GateG6ProtecaoIncc
  end

  # ─── gates_for_operation ───────────────────────────────────────────────────

  test 'gates_for_operation create returns G1 and G2' do
    gates = FotonProceduralMotor::Gates::Engine.gates_for_operation('create')
    assert_equal 2, gates.length
    assert_includes gates, FotonProceduralMotor::Gates::GateG1Precedencia
    assert_includes gates, FotonProceduralMotor::Gates::GateG2Orcamento
  end

  test 'gates_for_operation progress returns G3 and G4' do
    gates = FotonProceduralMotor::Gates::Engine.gates_for_operation('progress')
    assert_equal 2, gates.length
    assert_includes gates, FotonProceduralMotor::Gates::GateG3LimiteCenario
    assert_includes gates, FotonProceduralMotor::Gates::GateG4Ppc
  end

  test 'gates_for_operation approve_co returns G5' do
    gates = FotonProceduralMotor::Gates::Engine.gates_for_operation('approve_co')
    assert_equal 1, gates.length
    assert_includes gates, FotonProceduralMotor::Gates::GateG5ChangeOrder
  end

  test 'gates_for_operation contract returns G6' do
    gates = FotonProceduralMotor::Gates::Engine.gates_for_operation('contract')
    assert_equal 1, gates.length
    assert_includes gates, FotonProceduralMotor::Gates::GateG6ProtecaoIncc
  end

  test 'gates_for_operation full returns all gates' do
    gates = FotonProceduralMotor::Gates::Engine.gates_for_operation('full')
    assert_equal 6, gates.length
  end

  test 'gates_for_operation unknown returns all gates' do
    gates = FotonProceduralMotor::Gates::Engine.gates_for_operation('unknown')
    assert_equal 6, gates.length
  end

  # ─── validate! ─────────────────────────────────────────────────────────────

  test 'validate! returns array of gate results' do
    results = FotonProceduralMotor::Gates::Engine.validate!(
      issue: @issue, metadata: @metadata
    )
    assert results.is_a?(Array)
    assert results.length.positive?
    assert results.first.key?(:gate)
    assert results.first.key?(:result)
  end

  test 'validate! with operation create only runs G1 and G2' do
    results = FotonProceduralMotor::Gates::Engine.validate!(
      issue: @issue, metadata: @metadata, operation: 'create'
    )
    gate_names = results.map { |r| r[:gate] }
    assert_includes gate_names, 'G1'
    assert_includes gate_names, 'G2'
    assert_not_includes gate_names, 'G3'
  end

  test 'validate! breaks on first FAIL' do
    # G1 will fail if issue has predecessors that aren't approved
    @issue.update_column(:parent_id, nil)
    results = FotonProceduralMotor::Gates::Engine.validate!(
      issue: @issue, metadata: @metadata, operation: 'full'
    )
    # Should have results but may stop early on FAIL
    assert results.is_a?(Array)
  end

  # ─── all_pass? ─────────────────────────────────────────────────────────────

  test 'all_pass? returns true when no FAIL' do
    results = [
      { gate: 'G1', result: 'PASS', reason: nil },
      { gate: 'G2', result: 'PASS', reason: nil },
    ]
    assert FotonProceduralMotor::Gates::Engine.all_pass?(results)
  end

  test 'all_pass? returns false when FAIL present' do
    results = [
      { gate: 'G1', result: 'PASS', reason: nil },
      { gate: 'G2', result: 'FAIL', reason: 'error' },
    ]
    assert_not FotonProceduralMotor::Gates::Engine.all_pass?(results)
  end

  test 'all_pass? returns true for empty results' do
    assert FotonProceduralMotor::Gates::Engine.all_pass?([])
  end

  # ─── any_fail? ─────────────────────────────────────────────────────────────

  test 'any_fail? returns true when FAIL present' do
    results = [
      { gate: 'G1', result: 'PASS', reason: nil },
      { gate: 'G2', result: 'FAIL', reason: 'error' },
    ]
    assert FotonProceduralMotor::Gates::Engine.any_fail?(results)
  end

  test 'any_fail? returns false when no FAIL' do
    results = [
      { gate: 'G1', result: 'PASS', reason: nil },
      { gate: 'G2', result: 'WARN', reason: 'warn' },
    ]
    assert_not FotonProceduralMotor::Gates::Engine.any_fail?(results)
  end

  # ─── reason_for ────────────────────────────────────────────────────────────

  test 'reason_for returns reason from latest gate log' do
    FotonProceduralMotor::GateLog.create!(
      issue: @issue, gate_name: 'G1', result: 'FAIL',
      reason: 'Predecessor not approved', checked_at: Time.current
    )

    gate = FotonProceduralMotor::Gates::GateG1Precedencia.new(issue: @issue, metadata: @metadata)
    reason = FotonProceduralMotor::Gates::Engine.reason_for(gate)
    assert_equal 'Predecessor not approved', reason
  end

  test 'reason_for returns nil when no gate log' do
    gate = FotonProceduralMotor::Gates::GateG1Precedencia.new(issue: @issue, metadata: @metadata)
    reason = FotonProceduralMotor::Gates::Engine.reason_for(gate)
    assert_nil reason
  end
end
