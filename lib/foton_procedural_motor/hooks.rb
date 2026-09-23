# frozen_string_literal: true

module FotonProceduralMotor
  class Hooks < Redmine::Hook::ViewListener
    def view_layouts_base_html_head(context = {})
      controller = context[:controller]
      return '' unless controller.respond_to?(:controller_name)

      motor_controllers = %w[issues scenarios dashboard activities drafts scenario_issues]
      motor_namespaces = %w[motor]
      # Deriva o namespace do controller a partir do nome da classe
      # (ex.: "Motor::IssuesController" => "motor"). O método
      # `controller.module_name` NÃO existe em controllers Redmine/Rails puros
      # e levantava NoMethodError (500 em toda página de layout).
      controller_namespace = controller.class.name.deconstantize.underscore
      return '' unless motor_namespaces.include?(controller_namespace) || motor_controllers.include?(controller.controller_name)

      stylesheet_link_tag 'procedural-motor.css', plugin: :foton_procedural_motor
    end
  end
end
