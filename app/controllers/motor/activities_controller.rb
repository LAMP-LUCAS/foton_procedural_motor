# frozen_string_literal: true

module Motor
  class ActivitiesController < BaseController
    include FotonProceduralMotor::CustomFieldAssignment
    before_action :find_activity, only: %i[show progress issues]

    private

    def required_permission
      action_name.in?(%w[create update progress]) ? :manage_motor_issues : :view_motor_audit
    end

    public

    # GET /motor/activities/:id
    def show
      render json: serialize_activity(@issue, @metadata)
    end

    # POST /motor/activities
    def create
      tracker = ::Tracker.find_by(name: params[:tracker_name] || 'Atividade')
      return render json: { error: 'tracker_name invalid' }, status: :unprocessable_entity unless tracker

      @project = ::Project.find(params[:project_id]) if params[:project_id]
      return render json: { error: 'project_id invalid' }, status: :unprocessable_entity unless @project

      issue = ::Issue.new(
        subject: params[:subject],
        description: params[:description],
        project_id: @project.id,
        tracker_id: tracker.id,
        status_id: ::IssueStatus.find_by(name: 'Nova')&.id,
        author_id: User.current.id
      )

      if issue.save
        custom_fields = params[:custom_fields] || {}
        assign_custom_fields(issue, custom_fields)
        issue.save!

        metadata = FotonProceduralMotor::IssueMetadata.create!(
          issue_id: issue.id,
          scenario_id: params[:scenario_id],
          pm_state: :draft
        )

        create_precedence_relations(issue, params[:precedencia_ids])

        FotonProceduralMotor::AuditLog.log!(
          event: 'activity.motor_created',
          issue: issue,
          scenario: metadata.scenario,
          actor: User.current,
          data: { custom_fields: custom_fields }
        )

        render json: serialize_activity(issue, metadata), status: :created
      else
        render json: { errors: issue.errors.full_messages }, status: :unprocessable_entity
      end
    end

    # PUT /motor/activities/:id/progress
    def progress
      progress_params = params[:progress] || {}

      custom_fields = {
        'percentual_executado' => progress_params[:percentual_executado],
        'custo_incorrido' => progress_params[:custo_incorrido],
        'data_inicio_real' => progress_params[:data_inicio_real],
        'data_fim_real' => progress_params[:data_fim_real]
      }.compact

      assign_custom_fields(@issue, custom_fields)

      @issue.save!

      gate_results = FotonProceduralMotor::Gates::Engine.validate!(
        issue: @issue, metadata: @metadata, scenario: @metadata&.scenario
      )

      FotonProceduralMotor::AuditLog.log!(
        event: 'activity.progress_updated',
        issue: @issue,
        actor: User.current,
        data: { progress: progress_params, gates: gate_results }
      )

      render json: {
        id: @issue.id,
        percentual_executado: custom_fields['percentual_executado']&.to_f,
        custo_incorrido: custom_fields['custo_incorrido']&.to_f,
        updated_on: @issue.updated_on,
        gates_passed: gate_results.select { |g| g[:result] == 'PASS' }.map { |g| g[:gate] }
      }
    end

    # GET /motor/activities/:id/issues
    def issues
      child_issues = @issue.children.includes(:tracker, :status).map do |child|
        {
          id: child.id,
          tracker: child.tracker&.name,
          subject: child.subject,
          status: child.status&.name
        }
      end

      render json: {
        activity_id: @issue.id,
        issues: child_issues,
        total: child_issues.length
      }
    end

    private

    def find_activity
      @issue = ::Issue.find(params[:id])
      @metadata = FotonProceduralMotor::IssueMetadata.find_or_initialize_by(issue_id: @issue.id)
    rescue ActiveRecord::RecordNotFound
      render json: { error: 'Atividade não encontrada', issue_id: params[:id] }, status: :not_found
    end

    def create_precedence_relations(issue, precedence_ids)
      return unless precedence_ids.present?

      ids = precedence_ids.to_s.split(',').map(&:strip).map(&:to_i).reject(&:zero?)
      ids.each do |predecessor_id|
        predecessor = ::Issue.find_by(id: predecessor_id)
        next unless predecessor

        ::IssueRelation.create!(
          issue_from: predecessor,
          issue_to: issue,
          relation_type: 'precedes'
        )
      end
    end

    def serialize_activity(issue, metadata)
      custom_fields = {}
      issue.custom_field_values.each do |cf, value|
        custom_fields[cf.name] = value if value.present?
      end

      relations = issue.relations_from.map do |r|
        { type: r.relation_type, issue_id: r.issue_to_id }
      end + issue.relations_to.map do |r|
        { type: r.relation_type, issue_id: r.issue_from_id }
      end

      {
        id: issue.id,
        subject: issue.subject,
        tracker: issue.tracker&.name,
        project_id: issue.project_id,
        status: issue.status&.name,
        custom_fields: custom_fields,
        relations: relations,
        created_on: issue.created_on,
        updated_on: issue.updated_on
      }
    end
  end
end
