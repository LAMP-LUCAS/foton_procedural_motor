# frozen_string_literal: true

# D5.1 L10 — Adiciona description ao Scenario
class AddDescriptionToMotorScenarios < ActiveRecord::Migration[7.1]
  def change
    add_column :foton_procedural_motor_scenarios, :description, :text
  end
end
