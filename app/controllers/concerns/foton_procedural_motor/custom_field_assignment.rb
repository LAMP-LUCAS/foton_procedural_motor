# frozen_string_literal: true

module FotonProceduralMotor
  module CustomFieldAssignment
    extend ActiveSupport::Concern

    private

    def assign_custom_fields(issue, fields)
      cf_values = {}
      fields.each do |name, value|
        cf = ::IssueCustomField.find_by(name: name)
        next unless cf
        cf_values[cf.id] = value.to_s
      end
      issue.custom_field_values = cf_values if cf_values.present?
    end
  end
end
