# frozen_string_literal: true

module Motor
  class BaseController < ApplicationController
    skip_forgery_protection
    include FotonProceduralMotor::ApiKeyAuth
    include FotonProceduralMotor::RateLimiting

    before_action :authenticate_api_key
    before_action :check_rate_limit
    before_action :verify_module_enabled
    before_action :authorize_access!

    rescue_from ActiveRecord::RecordNotFound do |e|
      render json: { error: 'Resource not found' }, status: :not_found
    end

    rescue_from ActiveRecord::RecordInvalid do |e|
      render json: { error: e.message }, status: :unprocessable_entity
    end

    rescue_from ActionController::ParameterMissing do |e|
      render json: { error: "Missing parameter: #{e.param}" }, status: :bad_request
    end

    private

    def verify_module_enabled
      return unless @project
      return if @project.module_enabled?(:procedural_motor)

      render json: { error: 'Procedural Motor module is not enabled for this project' }, status: :forbidden
    end

    def authorize_access!
      permission = required_permission
      return unless permission

      user = current_api_user || User.current
      return if user.admin?
      return if @project && user.roles_for_project(@project).any? { |r| r.has_permission?(permission) }

      render json: { error: 'Permission denied' }, status: :forbidden
    rescue => e
      Rails.logger.error("[Motor] Authorization error: #{e.message}")
      render json: { error: 'Authorization error' }, status: :internal_server_error
    end

    def required_permission
      nil
    end
  end
end
