require "test_helper"
require Rails.root.join("db/migrate/20261216120001_grant_request_amendment_to_jetty_manager")

class GrantRequestAmendmentToJettyManagerTest < ActiveSupport::TestCase
  CODE = "manifest_approvals.request_amendment".freeze

  test "grants the Jetty Manager role the permission it was seeded without, and no other role" do
    approve = create(:permission, code: "manifest_approvals.approve")
    create(:permission, code: CODE)
    jetty_manager = create(:role, kind: Role::JETTY_MANAGER, permissions: [approve])
    custom = create(:role, permissions: [approve])

    2.times { run_migration }

    assert_equal ["manifest_approvals.approve", CODE], jetty_manager.reload.permissions.pluck(:code).sort
    assert_equal ["manifest_approvals.approve"], custom.reload.permissions.pluck(:code)
  end

  test "creates a missing permission row with the metadata the catalog computes" do
    create(:role, kind: Role::JETTY_MANAGER)

    run_migration

    keys = %w[name platform_scope resource section section_order resource_order]

    assert_equal Permission::Catalog.fetch(CODE).values_at(*keys.map(&:to_sym)),
                 Permission.find_by!(code: CODE).attributes.values_at(*keys)
  end

  test "does nothing on a fresh database that has no roles yet" do
    run_migration

    assert_not Permission.exists?(code: CODE)
  end

  private

  def run_migration
    migration = GrantRequestAmendmentToJettyManager.new
    migration.suppress_messages { migration.up }
  end
end
