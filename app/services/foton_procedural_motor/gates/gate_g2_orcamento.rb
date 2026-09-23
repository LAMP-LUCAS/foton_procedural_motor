# frozen_string_literal: true

module FotonProceduralMotor
  module Gates
    # D2.2 §2.2 — G2: Orçamento Mínimo
    # Verifica que estado_orcamento = APROVADO quando issue é uma Atividade.
    class GateG2Orcamento < BaseGate
      GATE_NAME = 'G2'

      # D2.2 §2.2 — G2 só avalia quando estado_execucao muda
      def transition_relevant?
        custom_field_changed?('estado_execucao')
      end

      def evaluate
        return pass! unless issue.tracker&.name == 'Atividade'

        orcamento_cf = ::CustomField.find_by(name: 'estado_orcamento')
        return pass! unless orcamento_cf

        estado_orcamento = issue.custom_field_value(orcamento_cf).to_s
        return pass! if estado_orcamento.blank?

        if estado_orcamento == 'APROVADO'
          pass!
        else
          fail!(
            reason: "Orçamento não aprovado: estado atual é '#{estado_orcamento}', requer 'APROVADO'"
          )
        end
      end
    end
  end
end
