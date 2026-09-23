# frozen_string_literal: true

require_relative '../test_helper'

class MotorSetupTest < ActiveSupport::TestCase
  test 'auto_install! creates canonical trackers' do
    FotonProceduralMotor::Setup.auto_install!

    FotonProceduralMotor::Setup::TRACKER_DEFS.each do |defn|
      assert Tracker.exists?(name: defn[:name]), "Tracker should exist: #{defn[:name]}"
    end
  end

  test 'auto_install! creates domain custom fields' do
    FotonProceduralMotor::Setup.auto_install!

    FotonProceduralMotor::Setup::DOMAIN_FIELD_DEFS.each do |defn|
      cf_name = defn[:name]
      assert IssueCustomField.exists?(name: cf_name), "Domain custom field should exist: #{cf_name}"
    end
  end

  test 'auto_install! creates motor metadata custom fields' do
    FotonProceduralMotor::Setup.auto_install!

    FotonProceduralMotor::Setup::MOTOR_FIELD_DEFS.each do |defn|
      cf_name = defn[:name]
      assert IssueCustomField.exists?(name: cf_name), "Motor custom field should exist: #{cf_name}"
    end
  end

  test 'auto_install! is idempotent' do
    assert_nothing_raised do
      2.times { FotonProceduralMotor::Setup.auto_install! }
    end
  end

  test 'reset! clears all motor data' do
    FotonProceduralMotor::Setup.auto_install!

    project = Project.create!(name: 'Reset Test', identifier: 'reset-test')
    tracker = Tracker.find_by(name: 'Atividade')
    project.trackers << tracker unless project.trackers.include?(tracker)
    author = User.find_by(login: 'admin') || User.first
    issue = Issue.create!(subject: 'Reset test', project: project, tracker: tracker, status: IssueStatus.find_by(name: 'Nova'), author: author)
    FotonProceduralMotor::IssueMetadata.create!(issue_id: issue.id)

    assert FotonProceduralMotor::IssueMetadata.count > 0

    FotonProceduralMotor::Setup.reset!

    assert_equal 0, FotonProceduralMotor::IssueMetadata.count
    assert_equal 0, FotonProceduralMotor::GateLog.count
    assert_equal 0, FotonProceduralMotor::Scenario.count
  end
end
