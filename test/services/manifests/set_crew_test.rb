require "test_helper"

module Manifests
  class SetCrewTest < ActiveSupport::TestCase
    test "snapshots companies_crew fields onto crew_manifests" do
      manifest = create(:manifest)
      crew = create(:companies_crew, :approved, company_profile: manifest.company_profile, crew_name: "Ali",
                                                ic_number: "01-123456", nationality: "Bruneian")

      SetCrew.call(manifest, crew_ids: [crew.id])

      snapshot = manifest.crew_manifests.sole

      assert_equal "Ali", snapshot.crew_name
      assert_equal "01-123456", snapshot.ic_number
      assert_equal crew.id, snapshot.companies_crew_id
    end

    test "supports ad hoc crew with no companies_crew record" do
      manifest = create(:manifest)

      SetCrew.call(manifest, ad_hoc_crew: [{ crew_name: "Guest Crew", ic_number: "01-999999",
                                             nationality: "Malaysian" }])

      snapshot = manifest.crew_manifests.sole

      assert_equal "Guest Crew", snapshot.crew_name
      assert_equal "employment", snapshot.employment_type
      assert_nil snapshot.companies_crew_id
    end

    test "supports an ad hoc PVV crew identified by passport instead of IC" do
      manifest = create(:manifest)

      visitor = { crew_name: "Visitor", employment_type: "pvv", passport_number: "A1234567",
                  visa_expiry_date: 1.year.from_now.to_date }

      SetCrew.call(manifest, ad_hoc_crew: [visitor])

      snapshot = manifest.crew_manifests.sole

      assert_predicate snapshot, :pvv?
      assert_nil snapshot.ic_number
      assert_equal "A1234567", snapshot.passport_number
    end

    test "crew_ids snapshots default to the employment type" do
      manifest = create(:manifest)
      crew = create(:companies_crew, :approved, company_profile: manifest.company_profile)

      SetCrew.call(manifest, crew_ids: [crew.id])

      assert_equal "employment", manifest.crew_manifests.sole.employment_type
    end

    test "registered_crew copies employment type and passport details from the master record" do
      manifest = create(:manifest)
      employed = create(:companies_crew, :approved, company_profile: manifest.company_profile)
      expiry = 2.years.from_now.to_date
      visitor = create(:companies_crew, :approved, company_profile: manifest.company_profile, employment_type: "pvv",
                                                   passport_number: "P7654321", visa_expiry_date: expiry)

      SetCrew.call(manifest, registered_crew: [
                     { companies_crew_id: employed.id },
                     { "companies_crew_id" => visitor.id }
                   ])

      by_crew = manifest.crew_manifests.index_by(&:companies_crew_id)

      visitor_row = by_crew.fetch(visitor.id)

      assert_equal "employment", by_crew.fetch(employed.id).employment_type
      assert_equal ["pvv", "P7654321", expiry],
                   visitor_row.attributes.values_at("employment_type", "passport_number", "visa_expiry_date")
    end

    test "registered_crew never lets the request override identity data from the master record" do
      manifest = create(:manifest)
      crew = create(:companies_crew, :approved, company_profile: manifest.company_profile, crew_name: "Ali",
                                                ic_number: "01-123456")

      SetCrew.call(manifest, registered_crew: [{ companies_crew_id: crew.id, crew_name: "Hacker",
                                                 ic_number: "00-000000" }])

      snapshot = manifest.crew_manifests.sole

      assert_equal "Ali", snapshot.crew_name
      assert_equal "01-123456", snapshot.ic_number
    end

    test "registered crew does not accept a PVV override" do
      manifest = create(:manifest)
      crew = create(:companies_crew, :approved, company_profile: manifest.company_profile, passport_number: "P111")

      SetCrew.call(manifest, registered_crew: [{ companies_crew_id: crew.id, employment_type: "pvv" }])

      assert_equal "employment", manifest.crew_manifests.sole.employment_type
    end

    test "replace-all: a second call replaces the previous crew list rather than appending" do
      manifest = create(:manifest)
      first_crew = create(:companies_crew, :approved, company_profile: manifest.company_profile)
      second_crew = create(:companies_crew, :approved, company_profile: manifest.company_profile)

      SetCrew.call(manifest, crew_ids: [first_crew.id])

      assert_equal 1, manifest.crew_manifests.count

      SetCrew.call(manifest, crew_ids: [second_crew.id])

      assert_equal [second_crew.id], manifest.crew_manifests.pluck(:companies_crew_id)
    end

    test "rejects a crew member of another company" do
      manifest = create(:manifest)
      stranger = create(:companies_crew, :approved)

      assert_raises(ActiveRecord::RecordNotFound) { SetCrew.call(manifest, crew_ids: [stranger.id]) }
    end

    test "crew manifest blueprint falls back to the companies_crew position name for legacy bad snapshots" do
      manifest = create(:manifest)
      position = create(:position, name: "Deckhand", category: "Fisherman")
      crew = create(:companies_crew, :approved, company_profile: manifest.company_profile, position: position)
      snapshot = manifest.crew_manifests.create!(
        companies_crew: crew,
        crew_name: crew.crew_name,
        ic_number: crew.ic_number,
        position: "#<Position:0x123>"
      )

      data = CrewManifestBlueprint.render_as_hash(snapshot)

      assert_equal "Deckhand", data[:position]
    end
  end
end
