# frozen_string_literal: true

require_relative '../test_helper'

class GateCacheTest < ActiveSupport::TestCase
  def setup
    FotonProceduralMotor::Setup.auto_install!
    @project = Project.find_or_create_by(identifier: 'gate-cache-test') { |p| p.name = 'Gate Cache Test' }
    @tracker = Tracker.find_by(name: 'Atividade')
    @project.trackers << @tracker unless @project.trackers.include?(@tracker)
    @open_status = IssueStatus.find_by(name: 'Nova') || IssueStatus.first
    @author = User.find_by(login: 'admin') || User.first
    @issue = Issue.create!(
      subject: 'Cache Issue', project: @project, tracker: @tracker,
      status: @open_status, author: @author
    )
    @metadata = FotonProceduralMotor::IssueMetadata.create!(issue_id: @issue.id, pm_state: :draft)
    @cache = {}
  end

  # ─── fetch ────────────────────────────────────────────────────────────────

  test 'fetch with no cache calls block and stores result' do
    call_count = 0
    result = with_stubbed_cache do
      FotonProceduralMotor::Gates::GateCache.fetch(@issue, 'G1') do
        call_count += 1
        { gate: 'G1', result: 'PASS' }
      end
    end
    assert_equal 1, call_count
    assert_equal 'PASS', result[:result]
  end

  test 'fetch with cache returns cached value without calling block' do
    call_count = 0
    with_stubbed_cache do
      # First call → stores
      FotonProceduralMotor::Gates::GateCache.fetch(@issue, 'G1') do
        call_count += 1
        { gate: 'G1', result: 'PASS' }
      end
      # Second call → returns cached
      cached = FotonProceduralMotor::Gates::GateCache.fetch(@issue, 'G1') do
        call_count += 1
        { gate: 'G1', result: 'FAIL' }
      end
      assert_equal 'PASS', cached[:result]
    end
    assert_equal 1, call_count
  end

  # ─── invalidate ───────────────────────────────────────────────────────────

  test 'invalidate clears cache for issue' do
    with_stubbed_cache do
      FotonProceduralMotor::Gates::GateCache.fetch(@issue, 'G1') { { result: 'PASS' } }
      FotonProceduralMotor::Gates::GateCache.fetch(@issue, 'G2') { { result: 'PASS' } }

      FotonProceduralMotor::GATE_NAMES.each do |gn|
        key = FotonProceduralMotor::Gates::GateCache.cache_key(@issue, gn)
        assert @cache.key?(key), "Expected cache key to exist for #{gn}"
      end

      FotonProceduralMotor::Gates::GateCache.invalidate(@issue)

      FotonProceduralMotor::GATE_NAMES.each do |gn|
        key = FotonProceduralMotor::Gates::GateCache.cache_key(@issue, gn)
        assert_not @cache.key?(key), "Expected cache key to be cleared for #{gn}"
      end
    end
  end

  # ─── cache_key ────────────────────────────────────────────────────────────

  test 'cache_key returns namespaced key with issue id and gate name' do
    key = FotonProceduralMotor::Gates::GateCache.cache_key(@issue, 'G3')
    assert_equal "motor:gate:#{@issue.id}:G3", key
  end

  # ─── reset ────────────────────────────────────────────────────────────────

  test 'reset clears single gate cache for issue' do
    with_stubbed_cache do
      FotonProceduralMotor::Gates::GateCache.fetch(@issue, 'G1') { { result: 'PASS' } }
      key = FotonProceduralMotor::Gates::GateCache.cache_key(@issue, 'G1')
      assert @cache.key?(key)

      FotonProceduralMotor::Gates::GateCache.reset(@issue, 'G1')
      assert_not @cache.key?(key)
    end
  end

  private

  def with_stubbed_cache
    original_cache = Rails.cache
    cache_hash = @cache

    Rails.cache.define_singleton_method(:read) do |key|
      cache_hash[key]
    end
    Rails.cache.define_singleton_method(:write) do |key, value, **opts|
      cache_hash[key] = value
    end
    Rails.cache.define_singleton_method(:delete) do |key|
      cache_hash.delete(key)
    end

    yield
  ensure
    # Restore original cache methods
    Rails.cache.define_singleton_method(:read) { |key| original_cache.read(key) }
    Rails.cache.define_singleton_method(:write) { |key, value, **opts| original_cache.write(key, value, **opts) }
    Rails.cache.define_singleton_method(:delete) { |key| original_cache.delete(key) }
  end
end
