# frozen_string_literal: true

# D5.1 M2 — Adiciona optimistic locking ao Scenario
class AddLockVersionToMotorScenarios < ActiveRecord::Migration[7.1]
  def change
    add_column :foton_procedural_motor_scenarios, :lock_version, :integer, default: 0, null: false
  end
end
