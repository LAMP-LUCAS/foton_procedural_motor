# frozen_string_literal: true

require_relative '../../test_helper'

class GatesEngineTest < ActiveSupport::TestCase
  def setup
    FotonProceduralMotor::Setup.auto_install!
    @project = Project.create!(name: 'Engine Test', identifier: "engine-test-#{SecureRandom.hex(4)}")
    @tracker = Tracker.find_by(name: 'Atividade')
    @project.trackers << @tracker unless @project.trackers.include?(@tracker)
    @open_status = IssueStatus.find_by(name: 'Nova') || IssueStatus.first
    @author = User.find_by(login: 'admin') || User.first
    @orcamento_cf = CustomField.find_by(name: 'estado_orcamento')
  end

  test 'all_pass? returns true when all gates pass' do
    results = [
      { gate: 'G1', result: 'PASS', reason: nil },
      { gate: 'G2', result: 'PASS', reason: nil }
    ]
    assert FotonProceduralMotor::Gates::Engine.all_pass?(results)
  end

  test 'all_pass? returns false when any gate fails' do
    results = [
      { gate: 'G1', result: 'PASS', reason: nil },
      { gate: 'G2', result: 'FAIL', reason: 'Budget exceeded' }
    ]
    assert_not FotonProceduralMotor::Gates::Engine.all_pass?(results)
  end

  test 'validate! returns results for all applicable gates' do
    issue = Issue.create!(subject: 'Validate test', project: @project, tracker: @tracker, status: @open_status, author: @author)
    issue.reload
    issue.update!(custom_field_values: { @orcamento_cf.id => 'APROVADO' })
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id)

    results = FotonProceduralMotor::Gates::Engine.validate!(issue: issue.reload, metadata: metadata)

    assert_kind_of Array, results
    assert results.length <= 6
    results.each do |r|
      assert_includes %w[G1 G2 G3 G4 G5 G6], r[:gate]
      assert_includes %w[PASS FAIL WARN], r[:result]
    end
  end
  test 'validate! stops at first FAIL (fail-fast)' do
    issue = Issue.create!(subject: 'Fail-fast test', project: @project, tracker: @tracker, status: @open_status, author: @author)
    # No orcamento set — G2 should FAIL
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id)

    results = FotonProceduralMotor::Gates::Engine.validate!(issue: issue, metadata: metadata)

    fail_index = results.index { |r| r[:result] == 'FAIL' }
    if fail_index
      assert results[fail_index + 1..].all? { |r| r[:result].nil? } ||
             results.length == fail_index + 1,
             'Engine should stop at first FAIL'
    end
  end

  test 'validate! returns PASS for all gates when all conditions met' do
    issue = Issue.create!(subject: 'All pass', project: @project, tracker: @tracker, status: @open_status, author: @author)
    issue.reload
    issue.update!(custom_field_values: { @orcamento_cf.id => 'APROVADO' })
    metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id)

    results = FotonProceduralMotor::Gates::Engine.validate!(issue: issue.reload, metadata: metadata)

    results.each do |r|
      assert_equal 'PASS', r[:result], "Gate #{r[:gate]} should PASS"
    end
  end
end
