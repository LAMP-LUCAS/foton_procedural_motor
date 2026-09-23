# frozen_string_literal: true

require_relative '../test_helper'

class ScenarioTest < ActiveSupport::TestCase
  def setup
    FotonProceduralMotor::Setup.auto_install!
    @project = Project.find_or_create_by(identifier: 'scenario-model-test') { |p| p.name = 'Scenario Model Test' }
    @tracker = Tracker.find_by(name: 'Atividade')
    @project.trackers << @tracker unless @project.trackers.include?(@tracker)
    @open_status = IssueStatus.find_by(name: 'Nova') || IssueStatus.first
    @author = User.find_by(login: 'admin') || User.first
    # Cleanup
    FotonProceduralMotor::GateLog.delete_all
    FotonProceduralMotor::IssueMetadata.delete_all
    FotonProceduralMotor::Scenario.where(project_id: @project.id).delete_all
  end

  # ─── VALIDATIONS ───────────────────────────────────────────────────────────

  test 'validates name presence' do
    scenario = FotonProceduralMotor::Scenario.new(project: @project, created_by: @author, status: :draft)
    assert_not scenario.valid?
    assert_includes scenario.errors[:name], 'cannot be blank'
  end

  test 'validates name uniqueness within project' do
    FotonProceduralMotor::Scenario.create!(project: @project, created_by: @author, name: 'Unique', status: :draft)
    duplicate = FotonProceduralMotor::Scenario.new(project: @project, created_by: @author, name: 'Unique', status: :draft)
    assert_not duplicate.valid?
    assert_includes duplicate.errors[:name], 'has already been taken'
  end

  test 'allows same name in different projects' do
    project2 = Project.find_or_create_by(identifier: 'scenario-model-test-2') { |p| p.name = 'Scenario Model Test 2' }
    FotonProceduralMotor::Scenario.create!(project: @project, created_by: @author, name: 'Same Name', status: :draft)
    scenario2 = FotonProceduralMotor::Scenario.new(project: project2, created_by: @author, name: 'Same Name', status: :draft)
    assert scenario2.valid?
  end

  # ─── ENUM STATUS ───────────────────────────────────────────────────────────

  test 'status enum works correctly' do
    scenario = FotonProceduralMotor::Scenario.create!(project: @project, created_by: @author, name: 'Enum Test', status: :draft)
    assert scenario.draft?

    scenario.update!(status: :active)
    assert scenario.active?

    scenario.update!(status: :archived)
    assert scenario.archived?
  end

  # ─── SCOPES ────────────────────────────────────────────────────────────────

  test 'active_for_project returns only active scenarios' do
    FotonProceduralMotor::Scenario.create!(project: @project, created_by: @author, name: 'Active', status: :active)
    FotonProceduralMotor::Scenario.create!(project: @project, created_by: @author, name: 'Draft', status: :draft)

    active = FotonProceduralMotor::Scenario.active_for_project(@project.id)
    assert_equal 1, active.count
    assert_equal 'Active', active.first.name
  end

  test 'draft_for_project returns only draft scenarios' do
    FotonProceduralMotor::Scenario.create!(project: @project, created_by: @author, name: 'Active', status: :active)
    FotonProceduralMotor::Scenario.create!(project: @project, created_by: @author, name: 'Draft', status: :draft)

    drafts = FotonProceduralMotor::Scenario.draft_for_project(@project.id)
    assert_equal 1, drafts.count
    assert_equal 'Draft', drafts.first.name
  end

  # ─── BRANCH ────────────────────────────────────────────────────────────────

  test 'branch creates new scenario with draft status' do
    original = FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'Original', status: :active, budget_baseline: 100000
    )

    branched = original.branch('Original (Branch)')

    assert branched.persisted?
    assert_equal 'Original (Branch)', branched.name
    assert branched.draft?
    assert_equal @project.id, branched.project_id
    assert_equal 100000, branched.budget_baseline
  end

  test 'branch moves issue_metadata to new scenario' do
    original = FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'Original', status: :active
    )
    issue = Issue.create!(subject: 'Branch Issue', project: @project, tracker: @tracker, status: @open_status, author: @author)
    meta = FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, scenario: original, pm_state: :approved)

    branched = original.branch('Branch')

    meta.reload
    assert_equal branched.id, meta.scenario_id
  end

  test 'branch preserves budget_baseline' do
    original = FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'Original', status: :active, budget_baseline: 250000
    )

    branched = original.branch('Branch')
    assert_equal 250000, branched.budget_baseline
  end

  test 'branch keeps original scenario intact' do
    original = FotonProceduralMotor::Scenario.create!(
      project: @project, created_by: @author, name: 'Original', status: :active
    )
    issue = Issue.create!(subject: 'Branch Issue', project: @project, tracker: @tracker, status: @open_status, author: @author)
    FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, scenario: original, pm_state: :approved)

    original.branch('Branch')

    original.reload
    assert_equal 'Original', original.name
    assert original.active?
  end

  # ─── ASSOCIATIONS ──────────────────────────────────────────────────────────

  test 'belongs_to project' do
    scenario = FotonProceduralMotor::Scenario.create!(project: @project, created_by: @author, name: 'Assoc', status: :draft)
    assert_equal @project.id, scenario.project_id
  end

  test 'belongs_to created_by' do
    scenario = FotonProceduralMotor::Scenario.create!(project: @project, created_by: @author, name: 'Assoc', status: :draft)
    assert_equal @author.id, scenario.created_by_id
  end

  test 'has_many issue_metadata' do
    scenario = FotonProceduralMotor::Scenario.create!(project: @project, created_by: @author, name: 'Assoc', status: :active)
    issue = Issue.create!(subject: 'Meta Issue', project: @project, tracker: @tracker, status: @open_status, author: @author)
    FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id, scenario: scenario, pm_state: :draft)

    assert_equal 1, scenario.issue_metadata.count
  end
end
