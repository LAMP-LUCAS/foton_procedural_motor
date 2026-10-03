# frozen_string_literal: true

# D5.1 M5 — Adiciona index composto em gate_logs para queries frequentes
class AddIndexesToMotorGateLogs < ActiveRecord::Migration[7.1]
  def change
    add_index :foton_procedural_motor_gate_logs, [:issue_id, :gate_name, :checked_at],
              name: 'idx_motor_gate_logs_issue_gate_checked'
    add_index :foton_procedural_motor_gate_logs, [:scenario_id, :gate_name],
              name: 'idx_motor_gate_logs_scenario_gate'
  end
end
