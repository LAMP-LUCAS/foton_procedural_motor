# frozen_string_literal: true

module FotonProceduralMotor
  module Gates
    # D2.2 §2.5 — G5: Change Order Limit
    # Soma dos impactos_custo de todos os COs com status_change_order = APROVADO
    # não pode exceder 15% do valor_total do Contrato.
    class GateG5ChangeOrder < BaseGate
      GATE_NAME = 'G5'

      # D2.2 §2.5 — G5 só avalia para Change Order com status_change_order mudanca
      def transition_relevant?
        return false unless applicable_tracker?
        custom_field_changed?('status_change_order')
      end

      def evaluate
        return pass! unless applicable_tracker?
        return pass! unless issue.project

        contract = find_contract
        return pass! unless contract

        valor_total = read_float(contract, 'valor_total')
        return pass! if valor_total.zero?

        limit = FotonProceduralMotor.gate_threshold(:g5)
        approved_co_impact = sum_approved_change_order_impact
        change_pct = (approved_co_impact / valor_total * 100).round(2)

        if change_pct <= limit
          pass!
        else
          fail!(
            reason: "Change Orders aprovados totalizam #{change_pct}% do contrato " \
                    "(limite: #{limit}%)"
          )
        end
      end

      private

      def applicable_tracker?
        issue.tracker&.name == 'Change Order'
      end

      def sum_approved_change_order_impact
        co_tracker = ::Tracker.find_by(name: 'Change Order')
        status_cf = ::CustomField.find_by(name: 'status_change_order')
        impacto_cf = ::CustomField.find_by(name: 'impacto_custo')

        return 0.0 unless co_tracker && status_cf && impacto_cf

        project_ids = issue.project.self_and_descendants.pluck(:id)
        approved_cos = ::Issue.where(
          project_id: project_ids,
          tracker_id: co_tracker.id
        ).joins(:custom_values).where(
          custom_values: { custom_field_id: status_cf.id, value: 'APROVADO' }
        )

        approved_cos.sum do |co|
          cf_val = co.custom_values.find { |cv| cv.custom_field_id == impacto_cf.id }&.value
          cf_val.to_f
        end
      end

      def read_float(record, field_name)
        cf = ::CustomField.find_by(name: field_name)
        return 0.0 unless cf
        record.custom_field_value(cf).to_f
      end
    end
  end
end
