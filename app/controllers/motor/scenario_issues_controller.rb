# frozen_string_literal: true

module Motor
  class ScenarioIssuesController < BaseController
    private

    def required_permission
      :view_motor_dashboard
    end

    public

    def index
      scenario = FotonProceduralMotor::Scenario.find(params[:scenario_id])
      page = (params[:page] || 1).to_i
      per_page = [(params[:per_page] || 50).to_i, 100].min
      offset = (page - 1) * per_page

      metadata = scenario.issue_metadata.includes(:issue).offset(offset).limit(per_page)
      total = scenario.issue_metadata.count

      render json: {
        issues: metadata.map { |m|
          {
            issue_id: m.issue_id,
            subject: m.issue&.subject,
            tracker: m.issue&.tracker&.name,
            pm_state: m.pm_state,
            assigned_to: m.issue&.assigned_to&.login
          }
        },
        total: total,
        page: page,
        per_page: per_page,
        total_pages: (total.to_f / per_page).ceil
      }
    end
  end
end
