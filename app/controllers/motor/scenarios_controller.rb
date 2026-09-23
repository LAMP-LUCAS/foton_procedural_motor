# frozen_string_literal: true

module Motor
  class ScenariosController < BaseController
    include FotonProceduralMotor::Serializable

    before_action :find_project, only: %i[index create]
    before_action :find_scenario, only: %i[show update destroy activate archive branch]

    private

    def required_permission
      action_name.in?(%w[create update destroy activate archive branch]) ? :manage_motor_scenarios : :view_motor_dashboard
    end

    public

    def index
      scenarios = if @project
                    FotonProceduralMotor::Scenario.where(project_id: @project.id)
                  else
                    user = current_api_user || User.current
                    accessible_project_ids = user.admin? ? Project.pluck(:id) : user.projects.pluck(:id)
                    FotonProceduralMotor::Scenario.where(project_id: accessible_project_ids)
                  end
      render json: scenarios.map { |s| serialize_scenario(s) }
    end

    def create
      @project ||= Project.find(params[:project_id]) if params[:project_id]
      return render json: { error: 'project_id is required' }, status: :unprocessable_entity unless @project

      scenario = FotonProceduralMotor::Scenario.new(scenario_params)
      scenario.project = @project
      scenario.created_by = User.current

      if scenario.save
        FotonProceduralMotor::AuditLog.log!(event: 'scenario.created', scenario: scenario, actor: User.current)
        render json: serialize_scenario(scenario), status: :created
      else
        render json: { errors: scenario.errors.full_messages }, status: :unprocessable_entity
      end
    end

    def show
      render json: serialize_scenario(@scenario)
    end

    def update
      if @scenario.update(scenario_params)
        render json: serialize_scenario(@scenario)
      else
        render json: { errors: @scenario.errors.full_messages }, status: :unprocessable_entity
      end
    end

    def destroy
      reason = params[:reason] || 'No reason provided'
      @scenario.update!(status: :archived)
      FotonProceduralMotor::AuditLog.log!(event: 'scenario.archived', scenario: @scenario, actor: User.current, data: { reason: reason })
      render json: { status: 'archived', reason: reason }
    end

    def activate
      FotonProceduralMotor::Scenario.where(project_id: @scenario.project_id, status: :active).find_each { |s| s.update!(status: :draft) }
      @scenario.update!(status: :active)
      FotonProceduralMotor::AuditLog.log!(event: 'scenario.activated', scenario: @scenario, actor: User.current)
      render json: serialize(@scenario)
    end

    def archive
      @scenario.update!(status: :archived)
      FotonProceduralMotor::AuditLog.log!(event: 'scenario.archived', scenario: @scenario, actor: User.current)
      render json: serialize_scenario(@scenario)
    end

    def branch
      new_name = params[:name] || "#{@scenario.name} (Branch #{Time.current.strftime('%Y%m%d')})"
      new_scenario = @scenario.branch(new_name)
      FotonProceduralMotor::AuditLog.log!(event: 'scenario.branched', scenario: new_scenario, actor: User.current, data: { from_scenario_id: @scenario.id })
      render json: serialize_scenario(new_scenario), status: :created
    end

    private

    def find_project
      @project = Project.find(params[:project_id]) if params[:project_id]
    end

    def find_scenario
      @scenario = FotonProceduralMotor::Scenario.find(params[:id])

      user = current_api_user || User.current
      project = Project.find_by(id: @scenario.project_id)
      unless user.admin? || (project && user.roles_for_project(project).any?)
        render json: { error: 'Access denied to this scenario' }, status: :forbidden
        return
      end
    end

    def scenario_params
      params.permit(:name, :budget_baseline, :status, :project_id, :description)
    end
  end
end
