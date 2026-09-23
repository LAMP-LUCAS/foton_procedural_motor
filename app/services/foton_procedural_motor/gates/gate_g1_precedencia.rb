# frozen_string_literal: true

module FotonProceduralMotor
  module Gates
    # D2.2 §2.1 — G1: Precedência WBS
    # Garante que todas as atividades precedentes tenham estado_plano = APROVADO
    class GateG1Precedencia < BaseGate
      GATE_NAME = 'G1'

      # D2.2 §2.1 — G1 só avalia quando estado_plano ou estado_execucao mudam
      def transition_relevant?
        any_custom_field_changed?('estado_plano', 'estado_execucao')
      end

      def evaluate
        predecessor_ids = parse_precedencia_ids
        return pass! if predecessor_ids.empty?

        predecessors = ::Issue.where(id: predecessor_ids)
        approved_cf = ::CustomField.find_by(name: 'estado_plano')
        return pass! unless approved_cf

        rejected = predecessors.reject do |p|
          p.custom_field_value(approved_cf) == 'APROVADO'
        end

        if rejected.empty?
          pass!
        else
          missing_ids = rejected.map(&:id)
          fail!(
            reason: "Precedência não satisfeita: atividades #{missing_ids.join(', ')} ainda não estão APROVADAS"
          )
        end
      end
    end
  end
end
