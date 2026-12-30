require "test_helper"
require Rails.root.join("db/migrate/20261229100001_add_fishing_gear_activation_permissions")

class AddFishingGearActivationPermissionsTest < ActiveSupport::TestCase
  CODES = %w[companies_vessel_approvals.deactivate companies_vessel_approvals.reactivate].freeze

  test "creates both permissions with the metadata the catalog computes" do
    run_migration

    keys = %w[name platform_scope resource section section_order resource_order]

    CODES.each do |code|
      assert_equal Permission::Catalog.fetch(code).values_at(*keys.map(&:to_sym)),
                   Permission.find_by!(code: code).attributes.values_at(*keys)
    end
  end

  test "grants them once to the DoFi Officer role and to no other role" do
    officer = create(:role, kind: Role::DOFI_OFFICER)
    approver = create(:role, permissions: [create(:permission, code: "companies_vessel_approvals.approve")])

    2.times { run_migration }

    assert_equal CODES, officer.reload.permissions.pluck(:code).sort
    assert_equal ["companies_vessel_approvals.approve"], approver.reload.permissions.pluck(:code)
  end

  test "down removes the rows and every grant" do
    officer = create(:role, kind: Role::DOFI_OFFICER)
    run_migration

    run_migration(:down)

    assert_not Permission.exists?(code: CODES)
    assert_empty officer.reload.permissions
  end

  private

  def run_migration(direction = :up)
    migration = AddFishingGearActivationPermissions.new
    migration.suppress_messages { migration.public_send(direction) }
  end
end
