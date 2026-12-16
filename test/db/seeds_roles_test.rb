require "test_helper"

# Exercises the real db/seeds/roles.rb. Runs inside this test's transaction, so nothing seeded here persists.
class SeedsRolesTest < ActiveSupport::TestCase
  setup do
    load_seed("permissions")
    load_seed("roles")
  end

  test "the DoFi Officer role holds every code of its platform, so admins are notified of everything" do
    assert_equal Permission::Catalog.codes_for_platform(Role::DOFI_OFFICER_PLATFORM).sort, codes(Role::DOFI_OFFICER)
  end

  test "the Jetty Manager role can review port-out/port-in and is notified about them" do
    assert_equal %w[manifest_approvals.approve manifest_approvals.list manifest_approvals.notify
                    manifest_approvals.request_amendment manifest_approvals.view], codes(Role::JETTY_MANAGER)
  end

  private

  # roles.rb defines a top-level constant; drop it so that loading the file again does not warn.
  def load_seed(name)
    Object.send(:remove_const, :ROLE_DEFINITIONS) if name == "roles" && Object.const_defined?(:ROLE_DEFINITIONS)
    capture_io { load Rails.root.join("db/seeds/#{name}.rb") }
  end

  def codes(kind) = Role.find_by!(kind:).permissions.pluck(:code).sort
end
