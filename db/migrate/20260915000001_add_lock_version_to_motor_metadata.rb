# frozen_string_literal: true

# D5.1 C3 — Adiciona optimistic locking ao IssueMetadata
class AddLockVersionToMotorMetadata < ActiveRecord::Migration[7.1]
  def change
    add_column :foton_procedural_motor_issue_metadata, :lock_version, :integer, default: 0, null: false
  end
end
