# frozen_string_literal: true

module FotonProceduralMotor
  module Patches
    module IssuePatch
      extend ActiveSupport::Concern

      included do
        has_one :foton_procedural_motor_metadata,
                class_name: 'FotonProceduralMotor::IssueMetadata',
                dependent: :destroy

        has_many :foton_procedural_motor_gate_logs,
                 class_name: 'FotonProceduralMotor::GateLog',
                 dependent: :destroy

        after_commit :evaluate_gates_on_change, on: [:update], if: :motor_issue?
      end

      private

      def motor_issue?
        FotonProceduralMotor::TRACKER_NAMES.include?(tracker&.name)
      end

      def evaluate_gates_on_change
        metadata = ensure_motor_metadata
        return unless created? || metadata.pm_state_previously_changed?
        return if Thread.current[:motor_validating] == id

        Thread.current[:motor_validating] = id
        metadata.with_lock do
          FotonProceduralMotor::Gates::Engine.validate!(
            issue: self,
            metadata: metadata,
            scenario: metadata.scenario
          )
        end
      ensure
        Thread.current[:motor_validating] = nil if Thread.current[:motor_validating] == id
      end

      def ensure_motor_metadata
        metadata = FotonProceduralMotor::IssueMetadata.find_or_initialize_by(issue_id: id)
        if metadata.new_record?
          metadata.pm_state = :draft
          metadata.save!
        end
        metadata
      end
    end
  end
end
