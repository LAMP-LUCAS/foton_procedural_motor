# frozen_string_literal: true

module FotonProceduralMotor
  # Logger estruturado do Procedural Motor.
  # Níveis: debug, info, warn, error, alert.
  # Formato: JSON estruturado para Auditoria.
  # Usa Rails.logger como output (buffered, gerenciado pelo Rails).
  class Logger
    LEVELS = %w[debug info warn error alert].freeze
    DEFAULT_LEVEL = 'info'

    def initialize(component:, level: DEFAULT_LEVEL, output: nil)
      @component = component
      @level = level
      @min_level_index = LEVELS.index(level) || LEVELS.index(DEFAULT_LEVEL)
      @output = output || Rails.logger
    end

    LEVELS.each do |log_level|
      define_method(log_level) do |message, data = {}|
        log(log_level, message, data)
      end
    end

    def child(sub_component)
      self.class.new(
        component: "#{@component}:#{sub_component}",
        level: @level,
        output: @output
      )
    end

    private

    def log(level, message, data)
      level_index = LEVELS.index(level)
      return if level_index < @min_level_index

      entry = {
        level: level,
        component: @component,
        message: message,
        data: data,
        timestamp: Time.now.utc.iso8601
      }

      @output.info(entry.to_json)
    end
  end
end
