# frozen_string_literal: true

class CreateMotorScenarios < ActiveRecord::Migration[7.1]
  def change
    create_table :foton_procedural_motor_scenarios do |t|
      t.references :project, null: false, foreign_key: true
      t.references :created_by, null: false, foreign_key: { to_table: :users }
      t.string :name, null: false
      t.integer :status, default: 0, null: false
      t.decimal :budget_baseline, precision: 15, scale: 2, default: 0
      t.timestamps
    end

    add_index :foton_procedural_motor_scenarios, [:project_id, :name], unique: true
    add_index :foton_procedural_motor_scenarios, :status
  end
end
