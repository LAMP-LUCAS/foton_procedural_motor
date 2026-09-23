# frozen_string_literal: true

module FotonProceduralMotor
  class GateLog < ActiveRecord::Base
    self.table_name = 'foton_procedural_motor_gate_logs'

    belongs_to :issue
    belongs_to :scenario, class_name: 'FotonProceduralMotor::Scenario', optional: true

    validates :gate_name, inclusion: { in: FotonProceduralMotor::GATE_NAMES }
    validates :result, inclusion: { in: %w[PASS FAIL WARN] }

    scope :by_gate, ->(gate) { where(gate_name: gate) }
    scope :by_scenario, ->(sid) { where(scenario_id: sid) }
    scope :failed, -> { where(result: 'FAIL') }
    scope :latest, -> { order(checked_at: :desc) }
    scope :recent, -> { where('checked_at > ?', 90.days.ago) }

    def self.cleanup_old!
      where('checked_at < ?', 90.days.ago).delete_all
    end

    def failed?
      result == 'FAIL'
    end
  end
end
