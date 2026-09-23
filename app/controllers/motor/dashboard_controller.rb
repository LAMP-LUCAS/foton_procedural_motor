# frozen_string_literal: true

module Motor
  class DashboardController < BaseController
    private

    def required_permission
      :view_motor_dashboard
    end

    public

    def index
      scenario_id = params[:scenario_id]
      project_id = params[:project_id]

      cache_key = "motor:dashboard:#{scenario_id}:#{project_id}:#{current_api_user&.id}"

      data = Rails.cache.fetch(cache_key, expires_in: 60.seconds) do
        if scenario_id
          scenario_dashboard(scenario_id)
        elsif project_id
          project_dashboard(project_id)
        else
          global_dashboard
        end
      end

      render json: data
    end

    private

    def scenario_dashboard(scenario_id)
      scenario = FotonProceduralMotor::Scenario.find(scenario_id)
      metadata = scenario.issue_metadata

      by_tracker = if metadata.exists?
                     metadata.joins(issue: :tracker).group('trackers.name').count
                   else
                     {}
                   end

      {
        scenario: { id: scenario.id, name: scenario.name, status: scenario.status },
        stats: {
          total: metadata.count,
          by_state: metadata.group(:pm_state).count,
          by_tracker: by_tracker
        },
        pending_approval: metadata.pending_approval.count,
        executing: metadata.executing.count,
        gates_summary: gates_summary(scenario)
      }
    end

    def project_dashboard(project_id)
      scenarios = FotonProceduralMotor::Scenario.where(project_id: project_id)
      active = scenarios.find_by(status: :active)

      {
        active_scenario: active ? { id: active.id, name: active.name } : nil,
        scenarios_count: scenarios.count,
        total_issues: FotonProceduralMotor::IssueMetadata.joins(:issue).where(issues: { project_id: project_id }).count
      }
    end

    def global_dashboard
      user = current_api_user || User.current
      accessible_project_ids = user.admin? ? Project.pluck(:id) : user.projects.pluck(:id)

      {
        total_scenarios: FotonProceduralMotor::Scenario.where(project_id: accessible_project_ids).count,
        total_issues: FotonProceduralMotor::IssueMetadata.joins(:issue).where(issues: { project_id: accessible_project_ids }).count,
        pending_approval: FotonProceduralMotor::IssueMetadata.joins(:issue).where(issues: { project_id: accessible_project_ids }).pending_approval.count,
        recent_gates: FotonProceduralMotor::GateLog
                       .joins(:issue)
                       .where(issues: { project_id: accessible_project_ids })
                       .order(checked_at: :desc)
                       .limit(10)
                       .map { |l|
          { gate: l.gate_name, result: l.result, issue_id: l.issue_id }
        }
      }
    end

    def gates_summary(scenario)
      latest_logs = FotonProceduralMotor::GateLog
                      .where(scenario_id: scenario.id)
                      .where(id: FotonProceduralMotor::GateLog
                        .select('MAX(id)')
                        .where(scenario_id: scenario.id)
                        .group(:gate_name))
                      .index_by(&:gate_name)

      FotonProceduralMotor::GATE_NAMES.map do |gate_name|
        log = latest_logs[gate_name]
        { gate: gate_name, result: log&.result || 'PENDING' }
      end
    end
  end
end
