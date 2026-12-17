require "test_helper"

class Notifications::OfficerRecipientsTest < ActiveSupport::TestCase
  CODE = "manifest_approvals.notify".freeze

  setup { @recipient = create_admin_recipient(CODE) }

  test "returns the active users whose role has the permission" do
    create(:user, role: create(:role))

    assert_equal [@recipient], Notifications::OfficerRecipients.call(CODE).to_a
  end

  test "leaves out inactive and discarded users" do
    create(:user, role: @recipient.role, status: "inactive")
    create(:user, role: @recipient.role).discard!

    assert_equal [@recipient], Notifications::OfficerRecipients.call(CODE).to_a
  end

  test "never returns fisherman-platform users, even if their role somehow holds the permission" do
    role = create(:role, :fisherman, permissions: [Permission.find_by!(code: CODE)])
    create(:user, role:, company_profile: role.company_profile, ic_number: "01-900001",
                  registration_type: "Commercial", fisherman_status: "active",
                  claimed_at: Time.current, brunei_id_verified_at: Time.current)

    assert_equal [@recipient], Notifications::OfficerRecipients.call(CODE).to_a
  end

  test "unticking the permission on a role stops its users being notified" do
    @recipient.role.permissions = []

    assert_empty Notifications::OfficerRecipients.call(CODE)
  end
end
