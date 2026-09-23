# frozen_string_literal: true

module FotonProceduralMotor
  module Gates
    # D2.2 §2.3 — G3: Limite Cenário
    # Se custo_incorrido > valor_contrato, bloqueia execução.
    # Se há Change Order com status_change_order = APROVADO, permite com aviso.
    class GateG3LimiteCenario < BaseGate
      GATE_NAME = 'G3'

      # D2.2 §2.3 — G3 só avalia quando custo_incorrido ou percentual_executado muda
      def transition_relevant?
        any_custom_field_changed?('custo_incorrido', 'percentual_executado')
      end

      def evaluate
        return pass! unless scenario

        custo_incorrido = read_float('custo_incorrido')
        valor_contrato = read_float('valor_total')

        return pass! if valor_contrato.zero?

        if custo_incorrido <= valor_contrato
          pass!
        elsif has_approved_change_order?
          warn!(
            reason: "Custo incorrido (#{custo_incorrido}) excede valor do contrato (#{valor_contrato}), " \
                    "mas há Change Order aprovado cobrindo a diferença"
          )
        else
          fail!(
            reason: "Custo incorrido (#{custo_incorrido}) excede valor do contrato (#{valor_contrato}) " \
                    "sem Change Order aprovado"
          )
        end
      end

      private

      def has_approved_change_order?
        change_order_tracker = ::Tracker.find_by(name: 'Change Order')
        return false unless change_order_tracker

        status_cf = ::CustomField.find_by(name: 'status_change_order')
        return false unless status_cf

        project_ids = issue.project.self_and_descendants.pluck(:id)
        ::Issue.where(
          project_id: project_ids,
          tracker_id: change_order_tracker.id
        ).joins(:custom_values).where(
          custom_values: { custom_field_id: status_cf.id, value: 'APROVADO' }
        ).exists?
      end

      def read_float(field_name)
        cf = ::CustomField.find_by(name: field_name)
        return 0.0 unless cf
        issue.custom_field_value(cf).to_f
      end
    end
  end
end
