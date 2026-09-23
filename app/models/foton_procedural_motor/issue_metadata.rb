# frozen_string_literal: true

module FotonProceduralMotor
  class IssueMetadata < ActiveRecord::Base
    self.table_name = 'foton_procedural_motor_issue_metadata'

    belongs_to :issue
    belongs_to :scenario, class_name: 'FotonProceduralMotor::Scenario', optional: true
    belongs_to :approved_by, class_name: 'User', optional: true

    enum :pm_state, {
      draft: 0,
      pending_approval: 1,
      approved: 2,
      rejected: 3,
      executing: 4,
      done: 5
    }

    validates :issue_id, uniqueness: true

    scope :by_scenario, ->(sid) { where(scenario_id: sid) }
    scope :by_state, ->(state) { where(pm_state: state) }
    scope :pending_approval, -> { where(pm_state: :pending_approval) }
    scope :executing, -> { where(pm_state: :executing) }

    def gate_result(gate_name)
      FotonProceduralMotor::GateLog
        .where(issue_id: issue_id, gate_name: gate_name)
        .order(checked_at: :desc)
        .first
    end

    def all_gates_pass?
      FotonProceduralMotor::GATE_NAMES.all? do |g|
        result = gate_result(g)
        result&.result == 'PASS' || result&.result == 'WARN'
      end
    end
  end
end
