require "test_helper"

class FishingGearLicenses::RenewTest < ActiveSupport::TestCase
  NEXT_LICENSE = { license_no: "FGL-NEW", issue_date: "2027-01-01", expiry_date: "2027-12-31" }.freeze

  setup do
    travel_to Time.utc(2026, 6, 1, 4)
    @profile = create(:company_profile, fisherman_card_no: "FGL-OLD", issue_date: "2026-01-01",
                                        license_expiry_date: "2026-12-31")
    travel 1.minute
  end

  # rubocop:disable Minitest/MultipleAssertions
  test "officers see the renewal at once, the fisherman after the current license's last day in Brunei" do
    renew(NEXT_LICENSE)

    assert_equal %w[FGL-NEW FGL-OLD], shown_licenses

    travel_to Time.utc(2026, 12, 31, 15, 59) # 23:59 in Brunei

    assert_equal %w[FGL-NEW FGL-OLD], shown_licenses
    assert_empty @profile.fishing_gear_licenses.expired

    travel_to Time.utc(2026, 12, 31, 16) # midnight in Brunei

    assert_equal %w[FGL-NEW FGL-NEW], shown_licenses
    assert_equal ["FGL-OLD"], @profile.fishing_gear_licenses.expired.pluck(:license_no)
  end
  # rubocop:enable Minitest/MultipleAssertions

  test "a late renewal is shown at once" do
    travel_to Time.utc(2027, 2, 1)
    renew(NEXT_LICENSE)

    assert_equal %w[FGL-NEW FGL-NEW], shown_licenses
  end

  test "refuses a second renewal while one is waiting" do
    renew(NEXT_LICENSE)
    result = FishingGearLicenses::Renew.call(@profile, NEXT_LICENSE.merge(expiry_date: "2028-12-31"))

    assert_predicate result, :failure?
    assert_equal 2, @profile.fishing_gear_licenses.count
  end

  test "refuses a renewal that is incomplete, does not expire later, or has expired" do
    [{ license_no: "" }, { expiry_date: "2026-12-31" }, { expiry_date: "2026-05-31" },
     { issue_date: "not a date" }, { issue_date: "2028-01-01" }].each do |change|
      result = FishingGearLicenses::Renew.call(CompanyProfile.find(@profile.id), NEXT_LICENSE.merge(change))

      assert_predicate result, :failure?, change.inspect
    end
    assert_equal ["FGL-OLD"], @profile.fishing_gear_licenses.pluck(:license_no)
    assert_equal "FGL-OLD", @profile.reload.fisherman_card_no
  end

  test "an individual without a license can get one, but only a complete one" do
    individual = create(:company_profile, :individual)

    assert_predicate FishingGearLicenses::Renew.call(individual, { license_no: "X" }), :failure?
    assert_predicate FishingGearLicenses::Renew.call(CompanyProfile.find(individual.id), NEXT_LICENSE), :success?
  end

  private

  def renew(attributes) = FishingGearLicenses::Renew.call(@profile, attributes).value!

  # [officer, fisherman]
  def shown_licenses
    profile = CompanyProfile.find(@profile.id)
    %i[default fisherman].map { CompanyProfileDetailBlueprint.render_as_hash(profile, view: it)[:fisherman_card_no] }
  end
end
