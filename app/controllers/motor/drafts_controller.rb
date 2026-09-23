# frozen_string_literal: true

module Motor
  class DraftsController < BaseController
    include FotonProceduralMotor::CustomFieldAssignment
    before_action :find_draft, only: %i[approve]

    private

    def required_permission
      :manage_motor_issues
    end

    public

    # POST /motor/drafts
    def create
      draft_params = params[:draft] || {}
      project = ::Project.find_by(id: draft_params[:project_id])
      return render json: { error: 'project_id invalid' }, status: :unprocessable_entity unless project

      tracker = ::Tracker.find_by(name: draft_params[:tracker_name] || 'Atividade')
      return render json: { error: 'tracker_name invalid' }, status: :unprocessable_entity unless tracker

      confidence_score = draft_params[:confidence_score]&.to_f || 0.0
      custom_fields = draft_params[:custom_fields] || {}

      issue = ::Issue.new(
        subject: draft_params[:subject],
        description: draft_params[:description],
        project_id: project.id,
        tracker_id: tracker.id,
        status_id: ::IssueStatus.find_by(name: 'Nova')&.id,
        author_id: User.current.id
      )

      if issue.save
        draft_id = "d-#{issue.id}"
        assign_custom_fields(issue, custom_fields)
        issue.save!

        metadata = FotonProceduralMotor::IssueMetadata.create!(
          issue_id: issue.id,
          pm_state: :pending_approval
        )

        FotonProceduralMotor::AuditLog.log!(
          event: 'draft.created',
          issue: issue,
          actor: User.current,
          data: {
            draft_id: draft_id,
            source: draft_params[:source],
            source_id: draft_params[:source_id],
            confidence_score: confidence_score
          }
        )

        render json: {
          draft_id: draft_id,
          issue_id: issue.id,
          status: 'PENDING_APPROVAL',
          confidence_score: confidence_score,
          created_on: issue.created_on
        }, status: :created
      else
        render json: { errors: issue.errors.full_messages }, status: :unprocessable_entity
      end
    end

    # PUT /motor/drafts/:id/approve
    def approve
      approval_params = params[:approval] || {}
      overrides = approval_params[:overrides] || {}

      if overrides.present?
        cf_values = {}
        overrides.each do |name, value|
          cf = ::IssueCustomField.find_by(name: name)
          next unless cf
          cf_values[cf.id] = value.to_s
        end
        if cf_values.present?
          cf_values.each do |cf_id, val|
            ::CustomValue.create!(
              customized: @issue,
              custom_field_id: cf_id,
              value: val
            )
          end
        end
      end

      @metadata.update!(
        pm_state: :approved,
        approved_at: Time.current,
        approved_by: User.current
      )

      FotonProceduralMotor::AuditLog.log!(
        event: 'draft.approved',
        issue: @issue,
        actor: User.current,
        data: {
          comment: approval_params[:comment],
          overrides: overrides
        }
      )

      FotonProceduralMotor::WebhookEmitter.emit!(
        event: 'draft.approved',
        issue: @issue,
        data: {
          draft_id: params[:id],
          issue_id: @issue.id,
          approved_by: User.current.login
        }
      )

      render json: {
        draft_id: params[:id],
        issue_id: @issue.id,
        status: 'APPROVED',
        approved_by: User.current.login,
        approved_on: @metadata.approved_at
      }
    end

    private

    def find_draft
      draft_id = params[:id]
      issue_id = draft_id.delete('d-').to_i
      @issue = ::Issue.find_by(id: issue_id)
      return render json: { error: 'Draft not found' }, status: :not_found unless @issue

      @metadata = FotonProceduralMotor::IssueMetadata.find_by(issue_id: @issue.id)
      return render json: { error: 'Metadata not found' }, status: :not_found unless @metadata
    rescue ActiveRecord::RecordNotFound
      render json: { error: 'Draft not found' }, status: :not_found
    end

  end
end
