require "test_helper"
require Rails.root.join("db/migrate/20261229120000_create_fishing_gear_licenses")

class CreateFishingGearLicensesTest < ActiveSupport::TestCase
  test "starts the history of every profile that has a complete license" do
    profile = create(:company_profile)
    create(:company_profile, :individual)
    FishingGearLicense.delete_all # as before the migration

    migration = CreateFishingGearLicenses.new
    migration.suppress_messages { migration.safety_assured { migration.send(:backfill) } }

    license = FishingGearLicense.sole

    assert_equal profile, license.company_profile
    assert_equal profile.fishing_gear_license_details, license.slice(*FishingGearLicense::DETAILS).symbolize_keys
  end
end
