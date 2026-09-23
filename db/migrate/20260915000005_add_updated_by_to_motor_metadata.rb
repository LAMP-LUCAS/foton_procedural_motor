# frozen_string_literal: true

# D5.1 L9 — Adiciona updated_by ao IssueMetadata
class AddUpdatedByToMotorMetadata < ActiveRecord::Migration[7.1]
  def change
    add_column :foton_procedural_motor_issue_metadata, :updated_by_id, :integer
    add_index :foton_procedural_motor_issue_metadata, :updated_by_id
  end
end
