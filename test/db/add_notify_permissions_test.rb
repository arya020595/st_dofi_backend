require "test_helper"
require Rails.root.join("db/migrate/20261216120000_add_notify_permissions")

class AddNotifyPermissionsTest < ActiveSupport::TestCase
  # notify code => the existing code whose holders receive it
  GRANTED_WITH = {
    "manifest_approvals.notify" => "manifest_approvals.approve",
    "capture_report_verifications.notify" => "capture_report_verifications.verify",
    "companies_vessel_approvals.notify" => "companies_vessel_approvals.approve",
    "companies_crew_approvals.notify" => "companies_crew_approvals.approve",
    "companies_document_approvals.notify" => "companies_document_approvals.approve"
  }.freeze

  test "creates every notify permission in the catalog, with the metadata the catalog computes" do
    run_migration

    assert_equal Permission::Catalog::CODES.grep(/\.notify\z/).sort, GRANTED_WITH.keys.sort
    GRANTED_WITH.each_key do |code|
      keys = %w[name platform_scope resource section section_order resource_order]

      assert_equal Permission::Catalog.fetch(code).values_at(*keys.map(&:to_sym)),
                   Permission.find_by!(code:).attributes.values_at(*keys)
    end
  end

  test "grants each one only to officer roles that could already act on that resource" do
    roles = GRANTED_WITH.transform_values { |code| create(:role, permissions: [create(:permission, code:)]) }

    run_migration

    roles.each { |notify_code, role| assert_equal [notify_code], notify_codes(role) }
  end

  test "grants all of them to the DoFi Officer role and none to other roles" do
    officer = create(:role, kind: Role::DOFI_OFFICER)
    reader = create(:role, permissions: [create(:permission, code: "manifest_approvals.view")])
    approve = create(:permission, code: "manifest_approvals.approve")
    fisherman = create(:role, :fisherman, permissions: [approve])

    run_migration

    assert_equal GRANTED_WITH.keys.sort, notify_codes(officer)
    assert_empty notify_codes(reader) + notify_codes(fisherman)
  end

  test "is idempotent" do
    role = create(:role, permissions: [create(:permission, code: "manifest_approvals.approve")])

    2.times { run_migration }

    assert_equal 1, Permission.where(code: "manifest_approvals.notify").count
    assert_equal ["manifest_approvals.notify"], notify_codes(role)
  end

  test "down removes the rows and every grant" do
    role = create(:role, permissions: [create(:permission, code: "manifest_approvals.approve")])
    run_migration

    run_migration(:down)

    assert_not Permission.exists?(["code LIKE ?", "%.notify"])
    assert_equal ["manifest_approvals.approve"], role.reload.permissions.pluck(:code)
  end

  private

  def run_migration(direction = :up)
    migration = AddNotifyPermissions.new
    migration.suppress_messages { migration.public_send(direction) }
  end

  def notify_codes(role) = role.reload.permissions.pluck(:code).grep(/\.notify\z/).sort
end
