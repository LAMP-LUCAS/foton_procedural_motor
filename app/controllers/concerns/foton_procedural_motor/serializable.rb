# frozen_string_literal: true

module FotonProceduralMotor
  module Serializable
    extend ActiveSupport::Concern

    private

    def serialize_metadata(metadata)
      {
        id: metadata.id,
        issue_id: metadata.issue_id,
        scenario_id: metadata.scenario_id,
        pm_state: metadata.pm_state,
        approved_at: metadata.approved_at,
        approved_by: metadata.approved_by&.login,
        created_at: metadata.created_at,
        updated_at: metadata.updated_at
      }
    end

    def serialize_scenario(scenario)
      {
        id: scenario.id,
        name: scenario.name,
        project_id: scenario.project_id,
        status: scenario.status,
        budget_baseline: scenario.budget_baseline,
        created_by: scenario.created_by&.login,
        description: scenario.description,
        issues_count: scenario.issue_metadata.size,
        created_at: scenario.created_at,
        updated_at: scenario.updated_at
      }
    end
  end
end
