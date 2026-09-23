# frozen_string_literal: true

class CreateMotorGateLogs < ActiveRecord::Migration[7.1]
  def change
    create_table :foton_procedural_motor_gate_logs do |t|
      t.references :issue, null: false, foreign_key: true
      t.bigint :scenario_id
      t.string :gate_name, null: false, limit: 10
      t.string :result, null: false, limit: 10
      t.text :reason
      t.datetime :checked_at, null: false
      t.timestamps
    end

    add_index :foton_procedural_motor_gate_logs, :gate_name
    add_index :foton_procedural_motor_gate_logs, [:issue_id, :gate_name, :checked_at],
              name: 'idx_motor_gate_logs_issue_gate_time'
  end
end
