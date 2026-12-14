require "test_helper"

class ProfilingTabTest < ActiveSupport::TestCase
  setup do
    @company_profile = create(:company_profile)
  end

  test "a new profile is incomplete" do
    assert_not_predicate @company_profile.reload, :profiling_complete?
    assert_equal "incomplete", @company_profile.profiling_status
  end

  test "the profile becomes complete only when the last empty tab gets its first record" do
    vessel = create(:companies_vessel, company_profile: @company_profile)
    create(:companies_fishing_gear, company_profile: @company_profile, companies_vessel: vessel)
    create(:companies_crew, company_profile: @company_profile)

    assert_not_predicate @company_profile.reload, :profiling_complete?

    create(:companies_document, company_profile: @company_profile)

    assert_predicate @company_profile.reload, :profiling_complete?
    assert_equal "required_approval", @company_profile.profiling_status
  end

  test "discarding the last record of a tab makes the profile incomplete, restoring it completes it again" do
    records = fill_every_tab
    crew = records[:crew]

    crew.discard

    assert_not_predicate @company_profile.reload, :profiling_complete?

    crew.undiscard

    assert_predicate @company_profile.reload, :profiling_complete?
  end

  test "a gear whose vessel is discarded no longer fills the fishing gear tab" do
    records = fill_every_tab
    create(:companies_vessel, company_profile: @company_profile)

    records[:vessel].discard

    assert_not_predicate @company_profile.reload, :profiling_complete?
  end

  test "losing a tab sends an approved profile back to pending" do
    records = fill_every_tab(approved: true)
    @company_profile.reload.update!(approval_status: "approved", approved_at: Time.current, date_approval: Date.current)

    records[:document].discard
    @company_profile.reload

    assert_equal %w[pending incomplete], [@company_profile.approval_status, @company_profile.profiling_status]
    assert_nil @company_profile.approved_at
  end

  # A profile approved before the completeness rule existed (only a boat, say) keeps its approval: the fisherman app
  # locks Request Port-Out while the profile is pending.
  test "a profile approved while a tab was still empty keeps its approval when a record is discarded" do
    create(:companies_vessel, :approved, company_profile: @company_profile)
    spare_vessel = create(:companies_vessel, :approved, company_profile: @company_profile)
    @company_profile.reload.update!(approval_status: "approved", approved_at: Time.current)

    spare_vessel.discard
    @company_profile.reload

    assert_equal %w[approved approved], [@company_profile.approval_status, @company_profile.profiling_status]
    assert_not_predicate @company_profile, :profiling_complete?
    assert_not_nil @company_profile.approved_at
  end

  test "an approved complete profile reports approved" do
    fill_every_tab(approved: true)
    @company_profile.reload.update!(approval_status: "approved")

    assert_equal "approved", @company_profile.profiling_status
  end

  private

  def fill_every_tab(approved: false)
    traits = approved ? [:approved] : []
    vessel = create(:companies_vessel, *traits, company_profile: @company_profile)
    { vessel:,
      gear: create(:companies_fishing_gear, *traits, company_profile: @company_profile, companies_vessel: vessel),
      crew: create(:companies_crew, *traits, company_profile: @company_profile),
      document: create(:companies_document, *traits, company_profile: @company_profile) }
  end
end
