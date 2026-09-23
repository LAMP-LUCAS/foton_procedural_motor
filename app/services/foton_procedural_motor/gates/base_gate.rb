# frozen_string_literal: true

module FotonProceduralMotor
  module Gates
    class BaseGate
      attr_reader :issue, :metadata, :scenario, :result, :reason

      def initialize(issue:, metadata:, scenario: nil)
        @issue = issue
        @metadata = metadata
        @scenario = scenario
        @result = nil
        @start_time = Time.current
      end

      # Override in subclasses to implement transition detection.
      # Return true if this gate should evaluate for the current save,
      # false to skip (returns PASS without running gate logic).
      def transition_relevant?
        true
      end

      def evaluate
        raise NotImplementedError, "#{self.class} must implement #evaluate"
      end

      def gate_name
        self.class::GATE_NAME
      end

      def pass!
        @result = 'PASS'
        log_result!
      end

      def fail!(reason:)
        @result = 'FAIL'
        @reason = reason
        log_result!(reason: reason)
      end

      def warn!(reason:)
        @result = 'WARN'
        @reason = reason
        log_result!(reason: reason)
      end

      private

      def log_result!(reason: nil)
        start_time = @start_time || Time.current
        duration = ((Time.current - start_time) * 1000).to_i

        GateLog.create!(
          issue_id: issue.id,
          scenario_id: scenario&.id,
          gate_name: gate_name,
          result: result,
          reason: reason,
          checked_at: Time.current,
          duration_ms: duration
        )
      end

      # Check if a custom field value changed in the last save.
      # Uses issue.previous_changes which is available in after_commit.
      def custom_field_changed?(field_name)
        cf = ::CustomField.find_by(name: field_name)
        return false unless cf

        # previous_changes stores changes as { "custom_field_values" => [{cf_id => old}, {cf_id => new}] }
        # or as attribute changes on the model
        changes = issue.previous_changes
        return false unless changes

        # Check if custom_field_values was changed and includes our field
        if changes.key?('custom_field_values')
          old_vals, new_vals = changes['custom_field_values']
          return false unless old_vals.is_a?(Hash) && new_vals.is_a?(Hash)
          return old_vals[cf.id.to_s] != new_vals[cf.id.to_s] || new_vals.key?(cf.id.to_s)
        end

        false
      end

      # Check if any of the specified custom fields changed
      def any_custom_field_changed?(*field_names)
        field_names.any? { |name| custom_field_changed?(name) }
      end

      protected

      def find_contract
        contrato_tracker = ::Tracker.find_by(name: 'Contrato')
        return nil unless contrato_tracker

        ::Issue.where(
          project_id: issue.project_id,
          tracker_id: contrato_tracker.id
        ).first
      end

      # Parse precedencia_ids custom field into array of integer IDs.
      # Shared by G1 (precedence check) and G4 (PPC calculation).
      def parse_precedencia_ids
        cf = ::CustomField.find_by(name: 'precedencia_ids')
        return [] unless cf
        raw = issue.custom_field_value(cf).to_s
        raw.split(',').map(&:strip).reject(&:blank?).map(&:to_i)
      end
    end
  end
end
