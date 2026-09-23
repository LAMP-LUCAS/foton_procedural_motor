# frozen_string_literal: true

# D5.1 L8 — Adiciona duration_ms ao GateLog para tracking de performance
class AddDurationMsToMotorGateLogs < ActiveRecord::Migration[7.1]
  def change
    add_column :foton_procedural_motor_gate_logs, :duration_ms, :integer
  end
end
