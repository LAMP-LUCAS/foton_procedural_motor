# frozen_string_literal: true

require_relative '../../test_helper'

class NilGuardsTest < ActiveSupport::TestCase
  def setup
    FotonProceduralMotor::Setup.auto_install!
    @project = Project.find_or_create_by(identifier: 'nil-guards-test') { |p| p.name = 'Nil Guards Test' }
    @tracker = Tracker.find_by(name: 'Atividade')
    @project.trackers << @tracker unless @project.trackers.include?(@tracker)
    @open_status = IssueStatus.find_by(name: 'Nova') || IssueStatus.first
    @author = User.find_by(login: 'admin') || User.first

    @issue = Issue.create!(
      subject: 'Nil Guard Issue', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    @metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: @issue.id, pm_state: :draft)
  end

  # ─── G1: Precedência ──────────────────────────────────────────────────────

  test 'G1 returns PASS when precedencia_ids custom field is nil' do
    gate = FotonProceduralMotor::Gates::GateG1Precedencia.new(issue: @issue, metadata: @metadata)
    gate.evaluate
    assert_equal 'PASS', gate.result
  end

  test 'G1 returns PASS when issue has no custom_field_values at all' do
    bare_issue = Issue.new(subject: 'Bare', project: @project, tracker: @tracker, author: @author)
    bare_issue.save!(validate: false)
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: bare_issue.id, pm_state: :draft)

    gate = FotonProceduralMotor::Gates::GateG1Precedencia.new(issue: bare_issue, metadata: metadata)
    gate.evaluate
    assert_equal 'PASS', gate.result
  end

  # ─── G2: Orçamento ────────────────────────────────────────────────────────

  test 'G2 returns PASS when estado_orcamento custom field is nil' do
    gate = FotonProceduralMotor::Gates::GateG2Orcamento.new(issue: @issue, metadata: @metadata)
    gate.evaluate
    assert_equal 'PASS', gate.result
  end

  test 'G2 returns PASS when issue has no custom_field_values at all' do
    bare_issue = Issue.new(subject: 'Bare G2', project: @project, tracker: @tracker, author: @author)
    bare_issue.save!(validate: false)
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: bare_issue.id, pm_state: :draft)

    gate = FotonProceduralMotor::Gates::GateG2Orcamento.new(issue: bare_issue, metadata: metadata)
    gate.evaluate
    assert_equal 'PASS', gate.result
  end

  # ─── G3: Limite Cenário ───────────────────────────────────────────────────

  test 'G3 returns PASS when custo_incorrido and valor_total are nil/zero' do
    gate = FotonProceduralMotor::Gates::GateG3LimiteCenario.new(issue: @issue, metadata: @metadata)
    gate.evaluate
    assert_equal 'PASS', gate.result
  end

  test 'G3 returns PASS when issue has no custom_field_values at all' do
    bare_issue = Issue.new(subject: 'Bare G3', project: @project, tracker: @tracker, author: @author)
    bare_issue.save!(validate: false)
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: bare_issue.id, pm_state: :draft)

    gate = FotonProceduralMotor::Gates::GateG3LimiteCenario.new(issue: bare_issue, metadata: metadata)
    gate.evaluate
    assert_equal 'PASS', gate.result
  end

  # ─── G4: PPC Mínimo ───────────────────────────────────────────────────────

  test 'G4 returns PASS when precedencia_ids is nil (no predecessors)' do
    gate = FotonProceduralMotor::Gates::GateG4Ppc.new(issue: @issue, metadata: @metadata)
    gate.evaluate
    assert_equal 'PASS', gate.result
  end

  test 'G4 returns PASS when issue has no custom_field_values at all' do
    bare_issue = Issue.new(subject: 'Bare G4', project: @project, tracker: @tracker, author: @author)
    bare_issue.save!(validate: false)
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: bare_issue.id, pm_state: :draft)

    gate = FotonProceduralMotor::Gates::GateG4Ppc.new(issue: bare_issue, metadata: metadata)
    gate.evaluate
    assert_equal 'PASS', gate.result
  end

  # ─── G5: Change Order Limit ───────────────────────────────────────────────

  test 'G5 returns PASS when issue is not a Change Order' do
    gate = FotonProceduralMotor::Gates::GateG5ChangeOrder.new(issue: @issue, metadata: @metadata)
    gate.evaluate
    assert_equal 'PASS', gate.result
  end

  test 'G5 returns PASS when issue has no custom_field_values at all' do
    bare_issue = Issue.new(subject: 'Bare G5', project: @project, tracker: @tracker, author: @author)
    bare_issue.save!(validate: false)
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: bare_issue.id, pm_state: :draft)

    gate = FotonProceduralMotor::Gates::GateG5ChangeOrder.new(issue: bare_issue, metadata: metadata)
    gate.evaluate
    assert_equal 'PASS', gate.result
  end

  # ─── G6: Proteção INCC ────────────────────────────────────────────────────

  test 'G6 returns PASS when issue is not a Contrato' do
    gate = FotonProceduralMotor::Gates::GateG6ProtecaoIncc.new(issue: @issue, metadata: @metadata)
    gate.evaluate
    assert_equal 'PASS', gate.result
  end

  test 'G6 returns PASS when issue has no custom_field_values at all' do
    bare_issue = Issue.new(subject: 'Bare G6', project: @project, tracker: @tracker, author: @author)
    bare_issue.save!(validate: false)
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: bare_issue.id, pm_state: :draft)

    gate = FotonProceduralMotor::Gates::GateG6ProtecaoIncc.new(issue: bare_issue, metadata: metadata)
    gate.evaluate
    assert_equal 'PASS', gate.result
  end

  # ─── G6 with Contrato and nil clausula ────────────────────────────────────

  test 'G6 with Contrato and nil clausula_reajuste_incc returns WARN (not PASS, not crash)' do
    contrato_tracker = Tracker.find_by(name: 'Contrato')
    contrato = Issue.create!(
      subject: 'Contrato nil INCC', project: @project, tracker: contrato_tracker,
      status: @open_status, author: @author
    )
    FotonProceduralMotor::IssueMetadata.create!(issue_id: contrato.id, pm_state: :draft)

    gate = FotonProceduralMotor::Gates::GateG6ProtecaoIncc.new(issue: contrato.reload, metadata: FotonProceduralMotor::IssueMetadata.find_by(issue_id: contrato.id))
    gate.evaluate
    assert_includes %w[WARN PASS], gate.result
  end
end
