require "test_helper"

module Manifests
  class CheckAvailabilityTest < ActiveSupport::TestCase
    setup do
      @company = create(:company_profile)
      @vessel = create(:companies_vessel, :approved, company_profile: @company, vessel_name: "Sinar 1")
      @support_vessel = create(:companies_vessel, :approved, :support_vessel, company_profile: @company,
                                                                              vessel_name: "Bantu 1")
      @captain = create(:companies_crew, :approved, company_profile: @company, crew_name: "Captain Rosli")
      @crew = create(:companies_crew, :approved, company_profile: @company, crew_name: "Jefri")
    end

    test "two vessels with different crew can be out at the same time" do
      put_to_sea(trip(vessel: @vessel, captain: @captain, crew: [@crew]))

      assert_predicate SubmitPortOut.call(trip, actor: nil), :success?
    end

    test "crew of a trip at sea can't join another port-out" do
      put_to_sea(trip(crew: [@crew]))

      assert_blocked trip(crew: [@crew]), "Crew still at sea until their vessel ports in: Jefri"
    end

    test "crew of a trip with a support vessel can't join another port-out" do
      put_to_sea(trip(crew: [@crew], support_vessels: [@support_vessel]))

      assert_blocked trip(crew: [@crew]), "Crew still at sea until their vessel ports in: Jefri"
    end

    test "a captain at sea can be neither captain nor crew of another port-out" do
      put_to_sea(trip(captain: @captain))
      message = "Crew still at sea until their vessel ports in: Captain Rosli"

      assert_blocked trip(captain: @captain), message
      assert_blocked trip(crew: [@captain]), message
    end

    test "a main vessel at sea can't port out again" do
      put_to_sea(trip(vessel: @vessel))

      assert_blocked trip(vessel: @vessel), "Vessels still at sea until they port in: Sinar 1"
    end

    test "a support vessel at sea can join another port-out neither as support nor as main vessel" do
      put_to_sea(trip(support_vessels: [@support_vessel]))
      message = "Vessels still at sea until they port in: Bantu 1"

      assert_blocked trip(support_vessels: [@support_vessel]), message
      assert_blocked trip(vessel: @support_vessel), message
    end

    test "reports crew and vessel conflicts together" do
      put_to_sea(trip(vessel: @vessel, captain: @captain, crew: [@crew]))

      assert_blocked trip(vessel: @vessel, captain: @captain, crew: [@crew]),
                     "Crew still at sea until their vessel ports in: Captain Rosli, Jefri",
                     "Vessels still at sea until they port in: Sinar 1"
    end

    test "a small-scale port-out is blocked too, and crew are released once port-in is submitted" do
      first = trip(category: "small_scale_company", crew: [@crew])
      SubmitPortOut.call(first, actor: nil).value!
      second = trip(category: "small_scale_company", crew: [@crew])

      assert_blocked second, "Crew still at sea until their vessel ports in: Jefri"

      first.update!(capture_report_skipped: true)
      SubmitPortIn.call(first, actor: nil).value!

      assert_predicate SubmitPortOut.call(second, actor: nil), :success?
    end

    test "commercial crew are released once port-in is approved, without waiting for verification" do
      first = put_to_sea(trip(crew: [@crew]))
      second = trip(crew: [@crew])
      CaptureReports::Create.call(first, {}).value!
      SubmitPortIn.call(first, actor: nil).value!

      assert_blocked second, "Crew still at sea until their vessel ports in: Jefri"

      ApprovePortIn.call(first, actor: nil).value!

      assert_predicate SubmitPortOut.call(second, actor: nil), :success?
    end

    test "an amended port-out can't be resubmitted with crew who went to sea meanwhile" do
      manifest = trip(crew: [@crew])
      SubmitPortOut.call(manifest, actor: nil).value!
      RequestAmendmentPortOut.call(manifest, actor: nil, remarks: "Fix the time").value!
      put_to_sea(trip(crew: [@crew]))

      assert_predicate ResubmitPortOut.call(manifest, actor: nil), :failure?
      assert_equal "amendment_required", manifest.reload.port_out_status
    end

    test "a draft can be prepared with crew who are still at sea" do
      put_to_sea(trip(crew: [@crew]))
      manifest = trip

      assert_predicate Update.call(manifest, { crew_ids: [@crew.id] }, company_profile: @company), :success?
    end

    private

    def trip(vessel: nil, captain: nil, crew: [], support_vessels: [], category: "commercial")
      vessel ||= create(:companies_vessel, :approved, company_profile: @company)
      manifest = create(:manifest, company_profile: @company, companies_vessel: vessel, captain_crew: captain,
                                   fisherman_category: category)
      SetCrew.call(manifest, crew_ids: crew.map(&:id))
      SetSupportVessels.call(manifest, support_vessel_ids: support_vessels.map(&:id), company_profile: @company,
                                       has_support_vessel: support_vessels.any?).value!
      manifest
    end

    def put_to_sea(manifest)
      SubmitPortOut.call(manifest, actor: nil).value!
      ApprovePortOut.call(manifest, actor: nil).value!
    end

    def assert_blocked(manifest, *messages)
      result = SubmitPortOut.call(manifest, actor: nil)

      assert_predicate result, :failure?
      assert_equal messages, result.failure.errors.full_messages
      assert_equal "draft", manifest.reload.port_out_status
    end
  end
end
