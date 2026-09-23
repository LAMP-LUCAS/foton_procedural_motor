# frozen_string_literal: true

module FotonProceduralMotor
  class AuditLog < ActiveRecord::Base
    self.table_name = 'foton_procedural_motor_audit_logs'

    belongs_to :issue, optional: true
    belongs_to :scenario, class_name: 'FotonProceduralMotor::Scenario', optional: true
    belongs_to :actor, class_name: 'User', optional: true

    validates :event, presence: true

    scope :recent, -> { order(created_at: :desc) }
    scope :by_event, ->(evt) { where(event: evt) }

    VALID_EVENTS = %w[
      issue.motor_registered issue.motor_updated issue.motor_approved issue.motor_rejected
      issue.approve_blocked
      scenario.created scenario.activated scenario.archived scenario.branched
      activity.motor_created activity.progress_updated
      draft.created draft.approved
      webhook.issue.approved webhook.issue.rejected webhook.draft.approved
      webhook.issue.approved.failed webhook.issue.rejected.failed webhook.draft.approved.failed
      webhook.issue.approved.skipped webhook.issue.rejected.skipped webhook.draft.approved.skipped
    ].freeze

    def self.log!(event:, issue: nil, scenario: nil, actor: nil, data: {})
      create!(
        event: event,
        issue_id: issue&.id,
        scenario_id: scenario&.id,
        actor_id: actor&.id,
        data: data,
        created_at: Time.current
      )
    end

    def self.cleanup_old!
      where('created_at < ?', 180.days.ago).delete_all
    end
  end
end
