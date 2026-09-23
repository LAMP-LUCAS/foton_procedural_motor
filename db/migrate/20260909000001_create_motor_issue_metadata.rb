# frozen_string_literal: true

class CreateMotorIssueMetadata < ActiveRecord::Migration[7.1]
  def change
    create_table :foton_procedural_motor_issue_metadata do |t|
      t.references :issue, null: false, foreign_key: true, index: { unique: true }
      t.bigint :scenario_id
      t.references :approved_by, foreign_key: { to_table: :users }
      t.integer :pm_state, default: 0, null: false
      t.datetime :approved_at
      t.timestamps
    end

    add_index :foton_procedural_motor_issue_metadata, :pm_state
    add_index :foton_procedural_motor_issue_metadata, :scenario_id
  end
end
