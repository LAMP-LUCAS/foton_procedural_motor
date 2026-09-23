# frozen_string_literal: true

module FotonProceduralMotor
  module Gates
    # D2.2 §2.4 — G4: PPC Mínimo
    # Percentual Planejado Concluído.
    # Calcula com base nas atividades listadas em precedencia_ids
    # que estão com estado_execucao = CONCLUIDO.
    class GateG4Ppc < BaseGate
      GATE_NAME = 'G4'

      # D2.2 §2.4 — G4 só avalia quando estado_plano muda
      def transition_relevant?
        custom_field_changed?('estado_plano')
      end

      def evaluate
        predecessor_ids = parse_precedencia_ids
        return pass! if predecessor_ids.empty?

        ppc = calculate_ppc(predecessor_ids)
        threshold = FotonProceduralMotor.gate_threshold(:g4)

        if ppc >= threshold
          pass!
        else
          fail!(
            reason: "PPC #{ppc}% está abaixo do mínimo de #{threshold}%"
          )
        end
      end

      private

      def calculate_ppc(predecessor_ids)
        execucao_cf = ::CustomField.find_by(name: 'estado_execucao')
        return 100 if execucao_cf.nil?

        total = ::Issue.where(id: predecessor_ids).count
        return 100 if total.zero?

        completed = ::Issue.where(id: predecessor_ids)
                     .joins(:custom_values)
                     .where(custom_values: { custom_field_id: execucao_cf.id, value: 'CONCLUIDO' })
                     .count

        (completed.to_f / total * 100).round(2)
      end
    end
  end
end
