require "test_helper"

# The Gear Status column on Profiling > View Profiling Details, and what a capture report's gear picker asks for.
class FishingGearActiveStatusTest < ActionDispatch::IntegrationTest
  setup do
    permissions = %w[list update].map { |action| create(:permission, code: "company_profiles.#{action}") }
    officer = create(:user, :officer_shaped, role: create(:role, kind: Role::DOFI_OFFICER, permissions: permissions),
                                             password: "Password123!", password_confirmation: "Password123!")
    @headers = auth_headers_for(officer, password: "Password123!")

    vessel = create(:companies_vessel)
    @active, @inactive = [true, false].map do |state|
      create(:companies_fishing_gear, company_profile: vessel.company_profile, companies_vessel: vessel, active: state)
    end
    @path = "/api/v1/admin/company_profiles/#{vessel.company_profile_id}/vessels/#{vessel.id}/fishing_gears"
  end

  test "the vessel's gear list shows inactive gear with its status" do
    get @path, headers: @headers

    assert_equal({ @active.id => true, @inactive.id => false },
                 response.parsed_body["data"].to_h { |gear| gear.values_at("id", "active") })
  end

  test "a picker can ask for active gear only" do
    get @path, params: { q: { active_eq: true } }, headers: @headers

    assert_equal [@active.id], response.parsed_body["data"].pluck("id")
  end

  test "a normal gear update cannot switch the status" do
    patch "#{@path}/#{@inactive.id}", params: { fishing_gear: { quantity: 2, active: true } },
                                      headers: @headers, as: :json

    assert_response :ok
    assert_not @inactive.reload.active
  end
end
