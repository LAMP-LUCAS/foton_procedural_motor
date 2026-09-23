# frozen_string_literal: true

class AddScenarioFkToMotorMetadata < ActiveRecord::Migration[7.1]
  def change
    add_foreign_key :foton_procedural_motor_issue_metadata, :foton_procedural_motor_scenarios, column: :scenario_id
    add_foreign_key :foton_procedural_motor_gate_logs, :foton_procedural_motor_scenarios, column: :scenario_id
    add_foreign_key :foton_procedural_motor_audit_logs, :foton_procedural_motor_scenarios, column: :scenario_id
  end
end
