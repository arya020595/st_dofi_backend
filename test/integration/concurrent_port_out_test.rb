require "test_helper"
require_relative "../support/committed_database_test"
require "timeout"

# Two port-outs sharing crew are different manifests, so only the company lock in Manifests::CheckAvailability keeps
# both from being approved at the same moment.
class ConcurrentPortOutTest < ActiveSupport::TestCase
  include CommittedDatabaseTest

  self.use_transactional_tests = false

  test "only one of two simultaneous approvals sharing a crew member succeeds" do
    company = create(:company_profile)
    crew = create(:companies_crew, :approved, company_profile: company)
    manifests = Array.new(2) { pending_port_out(company, crew) }

    results = approve_while_company_is_locked(company, manifests)

    assert_equal [false, true], results.map(&:success?).sort_by(&:to_s)
    assert_equal 1, Manifest.currently_out.where(id: manifests).count
  end

  private

  def pending_port_out(company, crew)
    manifest = create(:manifest, company_profile: company)
    Manifests::SetCrew.call(manifest, crew_ids: [crew.id])
    Manifests::SubmitPortOut.call(manifest, actor: nil).value!
  end

  # Holding the company row until both approvals queue behind it guarantees they overlap, without sleeps.
  def approve_while_company_is_locked(company, manifests)
    pids = Queue.new
    threads = []
    company.with_lock do
      threads = manifests.map { |manifest| approval_thread(manifest.id, pids) }
      waiting = Timeout.timeout(10) { Array.new(2) { pids.pop } }
      wait_until_blocked(waiting)
    end
    Timeout.timeout(20) { threads.map(&:value) }
  ensure
    threads.each { |thread| thread.kill if thread.alive? }
  end

  def approval_thread(manifest_id, pids)
    Thread.new do
      ActiveRecord::Base.connection_pool.with_connection do |connection|
        pids << connection.select_value("SELECT pg_backend_pid()")
        Manifests::ApprovePortOut.call(Manifest.find(manifest_id), actor: nil)
      end
    end
  end

  def wait_until_blocked(pids)
    Timeout.timeout(10) do
      Thread.pass until ActiveRecord::Base.uncached { pids.all? { |pid| blocked?(pid) } }
    end
  end

  def blocked?(pid)
    ActiveRecord::Base.connection.select_value("SELECT cardinality(pg_blocking_pids(#{pid.to_i})) > 0")
  end
end
