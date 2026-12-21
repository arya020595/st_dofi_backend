require "test_helper"

class Manifests::SetCrewProfilingTest < ActiveSupport::TestCase
  test "PVV profile is snapshotted using crew id only" do
    manifest = create(:manifest)
    crew = create(:companies_crew, :approved, company_profile: manifest.company_profile, employment_type: "pvv",
                                              ic_number: nil, passport_number: "P123",
                                              visa_expiry_date: Date.new(2028, 12, 31))

    Manifests::SetCrew.call(manifest, crew_ids: [crew.id])
    snapshot = manifest.crew_manifests.sole

    assert_equal ["pvv", "P123", Date.new(2028, 12, 31), nil],
                 snapshot.attributes.values_at("employment_type", "passport_number", "visa_expiry_date", "ic_number")
  end
end
