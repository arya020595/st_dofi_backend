require "test_helper"

class FishingGearLicenses::BulkRenewTest < ActiveSupport::TestCase
  setup do
    @profiles = create_list(:company_profile, 2).map(&:reload)
  end

  # rubocop:disable Minitest/MultipleAssertions
  test "renews changed rows, skips unchanged ones, and is harmless to repeat" do
    rows = [renewed_row(@profiles.first), current_row(@profiles.last)]

    assert_equal({ renewed: 1, skipped: 1 }, bulk_renew(rows).value!)
    assert_no_difference("FishingGearLicense.count") do
      assert_equal({ renewed: 0, skipped: 2 }, bulk_renew(rows).value!)
    end
    assert_equal "FGL-NEW", @profiles.first.reload.fisherman_card_no
  end
  # rubocop:enable Minitest/MultipleAssertions

  test "a dry run reports the same counts and saves nothing" do
    assert_no_difference(["FishingGearLicense.count", "Audited::Audit.count"]) do
      assert_equal({ renewed: 2, skipped: 0 }, bulk_renew(@profiles.map { renewed_row(it) }, dry_run: true).value!)
    end
    assert_not_equal "FGL-NEW", @profiles.first.reload.fisherman_card_no
  end

  test "one wrong row saves nothing, and every wrong row is reported" do
    rows = [renewed_row(@profiles.first), renewed_row(@profiles.last).merge(license_no: ""),
            renewed_row(@profiles.first).merge(profile_number: "DOF-UNKNOWN")]

    assert_no_difference("FishingGearLicense.count") do
      errors = bulk_renew(rows).failure[:errors]

      assert_equal [[1, @profiles.last.profile_number], [2, "DOF-UNKNOWN"]],
                   errors.pluck(:index, :profile_number)
      assert(errors.all? { it[:messages].any? })
    end
  end

  test "refuses repeated profile numbers" do
    errors = bulk_renew([renewed_row(@profiles.first)] * 2).failure[:errors]

    assert_equal [0, 1], errors.pluck(:index)
  end

  test "only reaches profiles in the scope" do
    assert_predicate bulk_renew([renewed_row(@profiles.first)], scope: CompanyProfile.none), :failure?
  end

  test "refuses too many rows" do
    rows = Array.new(FishingGearLicenses::BulkRenew::MAX_ROWS + 1) { renewed_row(@profiles.first) }

    assert_equal 1, bulk_renew(rows).failure[:errors].size
  end

  private

  def bulk_renew(rows, scope: CompanyProfile.kept, dry_run: false)
    FishingGearLicenses::BulkRenew.call(rows, scope:, dry_run:)
  end

  def current_row(profile)
    { profile_number: profile.profile_number, **profile.fishing_gear_license_details }
  end

  def renewed_row(profile)
    { profile_number: profile.profile_number, license_no: "FGL-NEW",
      issue_date: (profile.license_expiry_date + 1).iso8601,
      expiry_date: (profile.license_expiry_date + 1.year).iso8601 }
  end
end
