# frozen_string_literal: true

class CreateMotorAuditLogs < ActiveRecord::Migration[7.1]
  def change
    create_table :foton_procedural_motor_audit_logs do |t|
      t.references :issue, foreign_key: true
      t.bigint :scenario_id
      t.references :actor, foreign_key: { to_table: :users }
      t.string :event, null: false
      t.jsonb :data, default: {}
      t.datetime :created_at, null: false
    end

    add_index :foton_procedural_motor_audit_logs, :event
    add_index :foton_procedural_motor_audit_logs, :created_at
  end
end
