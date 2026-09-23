# frozen_string_literal: true

module FotonProceduralMotor
  module Gates
    # Cache de resultados de gates por issue + gate_name + updated_at.
    # Conforme D2.2 §6.1: TTL 5min, target hit rate ≥ 70%.
    class GateCache
      TTL = 5.minutes
      NAMESPACE = 'motor:gate:'.freeze

      def self.fetch(issue, gate_name, &block)
        key = cache_key(issue, gate_name)
        cached = Rails.cache.read(key)

        return cached if cached.present?

        result = yield
        Rails.cache.write(key, result, expires_in: TTL)
        result
      end

      def self.invalidate(issue)
        # TTL-based expiry: keys expire automatically after 5 minutes.
        # Avoids Rails.cache.keys which is Redis-specific.
        # If explicit invalidation is needed, use reset() for known gate names.
        FotonProceduralMotor::GATE_NAMES.each do |gate_name|
          reset(issue, gate_name)
        end
      end

      def self.cache_key(issue, gate_name)
        "#{NAMESPACE}#{issue.id}:#{gate_name}"
      end

      def self.reset(issue, gate_name)
        Rails.cache.delete(cache_key(issue, gate_name))
      end
    end
  end
end
