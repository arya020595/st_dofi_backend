require "test_helper"

class CompanyProfiles::SyncApprovalStatusTest < ActiveSupport::TestCase
  setup do
    @company_profile = create(:company_profile)
    @officer = create(:user, :officer_shaped, role: create(:role, kind: Role::DOFI_OFFICER))
  end

  test "approving every item of a profile with an empty tab keeps it pending" do
    vessel = create(:companies_vessel, :approved, company_profile: @company_profile)
    create(:companies_fishing_gear, :approved, company_profile: @company_profile, companies_vessel: vessel)
    create(:companies_crew, :approved, company_profile: @company_profile)

    CompanyProfiles::SyncApprovalStatus.refresh_after_review!(@company_profile.reload, actor: @officer)

    assert_equal %w[pending incomplete], [@company_profile.approval_status, @company_profile.profiling_status]
    assert_nil @company_profile.approved_at
  end

  test "approving the last item of a complete profile approves it" do
    vessel = create(:companies_vessel, :approved, company_profile: @company_profile)
    create(:companies_fishing_gear, :approved, company_profile: @company_profile, companies_vessel: vessel)
    create(:companies_crew, :approved, company_profile: @company_profile)
    create(:companies_document, :approved, company_profile: @company_profile)

    CompanyProfiles::SyncApprovalStatus.refresh_after_review!(@company_profile.reload, actor: @officer)

    assert_equal %w[approved approved], [@company_profile.approval_status, @company_profile.profiling_status]
    assert_equal @officer.id, @company_profile.approved_by
  end

  test "a complete profile with an item still pending is waiting for approval" do
    vessel = create(:companies_vessel, :approved, company_profile: @company_profile)
    create(:companies_fishing_gear, :approved, company_profile: @company_profile, companies_vessel: vessel)
    create(:companies_crew, company_profile: @company_profile)
    create(:companies_document, :approved, company_profile: @company_profile)

    CompanyProfiles::SyncApprovalStatus.refresh_after_review!(@company_profile.reload, actor: @officer)

    assert_equal %w[pending required_approval], [@company_profile.approval_status, @company_profile.profiling_status]
  end
end
