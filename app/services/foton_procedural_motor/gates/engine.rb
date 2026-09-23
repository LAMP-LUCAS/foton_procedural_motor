# frozen_string_literal: true

module FotonProceduralMotor
  module Gates
    class Engine
      # Mapeamento de operações para subset de gates (lazy evaluation)
      OPERATION_GATE_MAP = {
        'create'      => [GateG1Precedencia, GateG2Orcamento],
        'progress'    => [GateG3LimiteCenario, GateG4Ppc],
        'approve_co'  => [GateG5ChangeOrder],
        'contract'    => [GateG6ProtecaoIncc],
        'full'        => nil #nil = todos os gates
      }.freeze

      def self.gates
        [
          GateG1Precedencia,
          GateG2Orcamento,
          GateG3LimiteCenario,
          GateG4Ppc,
          GateG5ChangeOrder,
          GateG6ProtecaoIncc
        ]
      end

      # Retorna o subset de gates para uma operação
      def self.gates_for_operation(operation)
        OPERATION_GATE_MAP[operation] || gates
      end

      # Valida todos os gates ou apenas os relevantes para a operação.
      # operation: 'create' | 'progress' | 'approve_co' | 'contract' | 'full'
      # Se transition_relevant? retorna false, gate é skipped (result = PASS).
      def self.validate!(issue:, metadata:, scenario: nil, operation: 'full')
        selected_gates = gates_for_operation(operation)
        results = []
        selected_gates.each do |gate_class|
          begin
            gate = gate_class.new(issue: issue, metadata: metadata, scenario: scenario)
            if gate.transition_relevant?
              gate.evaluate
            else
              gate.pass!
            end
            results << { gate: gate.gate_name, result: gate.result, reason: gate.reason }
            break if gate.result == 'FAIL'
          rescue => e
            Rails.logger.error("[Motor] Gate #{gate_class.name} crashed: #{e.message}\n#{e.backtrace&.first(5)&.join("\n")}")
            results << { gate: gate_class.name.demodulize.underscore.sub('gate_', '').upcase, result: 'WARN', reason: "Gate error: #{e.message}" }
          end
        end
        results
      end

      def self.all_pass?(results)
        results.none? { |r| r[:result] == 'FAIL' }
      end

      def self.any_fail?(results)
        results.any? { |r| r[:result] == 'FAIL' }
      end
    end
  end
end
