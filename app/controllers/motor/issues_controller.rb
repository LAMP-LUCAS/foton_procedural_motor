# frozen_string_literal: true

module Motor
  class IssuesController < BaseController
    include FotonProceduralMotor::Serializable

    before_action :find_project, only: %i[create]
    before_action :find_issue, only: %i[show update approve reject gates audit]

    private

    def required_permission
      action_name.in?(%w[create update approve reject]) ? :manage_motor_issues : :view_motor_audit
    end

    public

    def create
      tracker = ::Tracker.find_by(name: params[:tracker_name])
      return render json: { error: 'tracker_name invalid' }, status: :unprocessable_entity unless tracker

      if params[:scenario_id]
        scenario = FotonProceduralMotor::Scenario.find_by(id: params[:scenario_id])
        return render json: { error: 'scenario_id invalid' }, status: :unprocessable_entity unless scenario
        return render json: { error: 'scenario is not active' }, status: :unprocessable_entity unless scenario.active?
      end

      issue = ::Issue.new(
        subject: params[:subject],
        description: params[:description],
        project_id: @project.id,
        tracker_id: tracker.id,
        status_id: ::IssueStatus.find_by(name: 'Nova')&.id,
        author_id: User.current.id
      )

      if issue.save
        metadata = FotonProceduralMotor::IssueMetadata.create!(
          issue_id: issue.id,
          scenario_id: params[:scenario_id],
          pm_state: :draft
        )
        FotonProceduralMotor::AuditLog.log!(event: 'issue.motor_registered', issue: issue, scenario: metadata.scenario, actor: User.current)
        render json: serialize_metadata(metadata), status: :created
      else
        render json: { errors: issue.errors.full_messages }, status: :unprocessable_entity
      end
    end

    def show
      render json: serialize_metadata(@metadata)
    end

    def update
      @metadata.assign_attributes(metadata_params)

      if @metadata.save
        FotonProceduralMotor::AuditLog.log!(event: 'issue.motor_updated', issue: @issue, actor: User.current, data: metadata_params)
        render json: serialize_metadata(@metadata)
      else
        render json: { errors: @metadata.errors.full_messages }, status: :unprocessable_entity
      end
    end

    def approve
      existing_logs = FotonProceduralMotor::GateLog
                        .where(issue_id: @issue.id)
                        .where(gate_name: FotonProceduralMotor::GATE_NAMES)
                        .group(:gate_name)
                        .pluck(:gate_name, Arel.sql('MAX(checked_at)'))

      if existing_logs.size == FotonProceduralMotor::GATE_NAMES.size
        results = FotonProceduralMotor::GATE_NAMES.map do |gate_name|
          latest = FotonProceduralMotor::GateLog
                     .where(issue_id: @issue.id, gate_name: gate_name)
                     .order(checked_at: :desc)
                     .first
          { gate: gate_name, result: latest.result, reason: latest.reason }
        end
      else
        results = FotonProceduralMotor::Gates::Engine.validate!(
          issue: @issue, metadata: @metadata, scenario: @metadata.scenario
        )
      end

      if FotonProceduralMotor::Gates::Engine.all_pass?(results)
        @metadata.with_lock do
          @metadata.update!(pm_state: :approved, approved_at: Time.current, approved_by: User.current)
        end
        FotonProceduralMotor::AuditLog.log!(event: 'issue.motor_approved', issue: @issue, actor: User.current)
        FotonProceduralMotor::WebhookEmitter.emit!(event: 'issue.approved', issue: @issue, data: { gates: results })
        render json: { status: 'approved', gates: results }
      else
        FotonProceduralMotor::AuditLog.log!(event: 'issue.approve_blocked', issue: @issue, actor: User.current, data: { gates: results })
        render json: { status: 'blocked', gates: results }, status: :unprocessable_entity
      end
    end

    def reject
      reason = params[:reason] || 'No reason provided'
      unless %w[draft pending_approval approved executing].include?(@metadata.pm_state)
        return render json: { error: "Cannot reject issue in state '#{@metadata.pm_state}'" }, status: :unprocessable_entity
      end
      @metadata.with_lock do
        @metadata.update!(pm_state: :rejected)
      end
      FotonProceduralMotor::AuditLog.log!(event: 'issue.motor_rejected', issue: @issue, actor: User.current, data: { reason: reason })
      FotonProceduralMotor::WebhookEmitter.emit!(event: 'issue.rejected', issue: @issue, data: { reason: reason })
      render json: { status: 'rejected', reason: reason }
    end

    def gates
      logs = FotonProceduralMotor::GateLog
               .where(issue_id: @issue.id)
               .order(checked_at: :desc)
               .limit(50)

      render json: logs.map { |l|
        { gate: l.gate_name, result: l.result, reason: l.reason, checked_at: l.checked_at }
      }
    end

    def audit
      logs = FotonProceduralMotor::AuditLog
               .where(issue_id: @issue.id)
               .order(created_at: :desc)
               .limit(100)

      render json: logs.map { |l|
        { event: l.event, actor: l.actor&.login, data: l.data, created_at: l.created_at }
      }
    end

    private

    def find_issue
      @issue = Issue.find(params[:id])
      @metadata = FotonProceduralMotor::IssueMetadata.find_by(issue_id: @issue.id)

      user = current_api_user || User.current
      unless user.admin? || user.roles_for_project(@issue.project).any?
        render json: { error: 'Access denied to this issue' }, status: :forbidden
        return
      end
    end

    def find_project
      @project = Project.find_by(id: params[:project_id])
      return if @project

      render json: { error: 'project_id is required' }, status: :unprocessable_entity
    end

    def metadata_params
      params.permit(:scenario_id)
    end
  end
end
