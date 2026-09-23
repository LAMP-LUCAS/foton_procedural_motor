# frozen_string_literal: true

module FotonProceduralMotor
  module Gates
    # D2.2 §2.6 — G6: Proteção INCC
    # Se o Contrato não possui clausula_reajuste_incc = SIM, bloqueia execução.
    class GateG6ProtecaoIncc < BaseGate
      GATE_NAME = 'G6'

      # D2.2 §2.6 — G6 só avalia para Contrato com status_contrato mudanca
      def transition_relevant?
        return false unless issue.tracker&.name == 'Contrato'
        custom_field_changed?('status_contrato')
      end

      def evaluate
        contract = find_contract
        return pass! unless contract

        clausula_cf = ::CustomField.find_by(name: 'clausula_reajuste_incc')
        return pass! unless clausula_cf

        clausula_value = contract.custom_field_value(clausula_cf).to_s

        if clausula_value == 'SIM'
          pass!
        else
          warn!(
            reason: "Contrato ##{contract.id} não possui cláusula de reajuste INCC"
          )
        end
      end

      private

    end
  end
end
