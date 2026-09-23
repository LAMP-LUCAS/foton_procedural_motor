# frozen_string_literal: true

require File.expand_path('../../../../config/environment', __FILE__)
require 'rails/test_help'

module FotonProceduralMotor
  class TestCase < ActiveSupport::TestCase
    def setup
      User.current = User.find_by(login: 'admin') || User.first
    end
  end
end
