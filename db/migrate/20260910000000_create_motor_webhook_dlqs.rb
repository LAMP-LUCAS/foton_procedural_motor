# frozen_string_literal: true

class CreateMotorWebhookDlqs < ActiveRecord::Migration[6.1]
  def change
    create_table :motor_webhook_dlqs do |t|
      t.string :event, null: false
      t.integer :issue_id
      t.text :payload, null: false
      t.text :error_message, null: false
      t.string :target_url, null: false
      t.boolean :processed, default: false, null: false
      t.datetime :processed_at
      t.timestamps
    end

    add_index :motor_webhook_dlqs, :event
    add_index :motor_webhook_dlqs, :issue_id
    add_index :motor_webhook_dlqs, :processed
    add_index :motor_webhook_dlqs, :created_at
  end
end
