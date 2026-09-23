# frozen_string_literal: true

module FotonProceduralMotor
  class Scenario < ActiveRecord::Base
    self.table_name = 'foton_procedural_motor_scenarios'

    belongs_to :project
    belongs_to :created_by, class_name: 'User'

    enum :status, { draft: 0, active: 1, archived: 2 }

    has_many :issue_metadata,
             class_name: 'FotonProceduralMotor::IssueMetadata',
             dependent: :nullify

    has_many :issues, through: :issue_metadata

    validates :name, presence: true
    validates :name, uniqueness: { scope: :project_id }

    scope :active_for_project, ->(pid) { where(project_id: pid, status: :active) }
    scope :draft_for_project, ->(pid) { where(project_id: pid, status: :draft) }

    def branch(new_name)
      new_scenario = Scenario.create!(
        project: project,
        created_by: created_by,
        name: new_name,
        status: :draft,
        budget_baseline: budget_baseline
      )

      issue_metadata.each do |meta|
        meta.dup.update(scenario: new_scenario)
      end

      FotonProceduralMotor::GateLog
        .where(scenario_id: id)
        .where('checked_at > ?', 30.days.ago)
        .find_each do |log|
          log.dup.update(scenario_id: new_scenario.id)
        end

      new_scenario
    end

    def total_cost
      issues.sum { |i| i.estimated_hours.to_f * i.project.estimated_hour_rate.to_f }
    end
  end
end
