require "test_helper"

module Api
  module V1
    module Fisherman
      class ManifestOptionsControllerTest < ActionDispatch::IntegrationTest
        setup do
          @password = "Password123!"
          @no_access_role = create(:role)
          @company_profile = create(:company_profile)
          @fisherman_role = create(:role, :fisherman, name: "Fisherman", company_profile: @company_profile,
                                                      permissions: [])
          @fisherman = create(:user, role: @fisherman_role, company_profile: @company_profile,
                                     ic_number: "01-800100", registration_type: "Commercial",
                                     password: @password, password_confirmation: @password)
          @plain_user = create(:user, role: @no_access_role, password: @password, password_confirmation: @password)
          @fisherman_headers = auth_headers_for(@fisherman, password: @password)
          @plain_headers = auth_headers_for(@plain_user, password: @password)
        end

        {
          vessels: [CompaniesVessel, :companies_vessel, "vessel_name"],
          crews: [CompaniesCrew, :companies_crew, "crew_name"]
        }.each do |endpoint, (_model, factory, name_field)|
          test "#{endpoint} return only approved company records for the logged-in company" do
            approved = create(factory, :approved, company_profile: @company_profile)
            create(factory, company_profile: @company_profile)
            create(factory, :approved)

            get "/api/v1/fisherman/#{endpoint}", headers: @plain_headers

            assert_response :forbidden

            get "/api/v1/fisherman/#{endpoint}", headers: @fisherman_headers

            assert_response :ok

            data = response.parsed_body.fetch("data")

            assert_equal [approved.public_send(name_field)], data.pluck(name_field)
          end
        end

        # Captains aren't their own resource — they're CompaniesCrew rows filtered to the
        # "Boat Captain" position, so this can't share the generic loop above (it also needs to
        # exclude approved crew in the right company with the wrong position).
        test "captains return only approved Boat Captain crew for the logged-in company" do
          boat_captain = create(:position, name: "Boat Captain")
          approved = create(:companies_crew, :approved, company_profile: @company_profile, position: boat_captain)
          create(:companies_crew, company_profile: @company_profile, position: boat_captain)
          create(:companies_crew, :approved, company_profile: @company_profile)
          create(:companies_crew, :approved, position: boat_captain)

          get "/api/v1/fisherman/captains", headers: @plain_headers

          assert_response :forbidden

          get "/api/v1/fisherman/captains", headers: @fisherman_headers

          assert_response :ok

          data = response.parsed_body.fetch("data")

          assert_equal [approved.crew_name], data.pluck("crew_name")
        end

        test "pickers keep crew, captains and vessels that are at sea in the list and flag them" do
          boat_captain = create(:position, name: "Boat Captain")
          at_sea = trip_assets(boat_captain)
          ashore = trip_assets(boat_captain)
          manifest = create(:manifest, :small_scale, company_profile: @company_profile,
                                                     companies_vessel: at_sea[:vessel], captain_crew: at_sea[:captain])
          ::Manifests::SetCrew.call(manifest, crew_ids: [at_sea[:crew].id])
          ::Manifests::SubmitPortOut.call(manifest, actor: nil).value!

          assert_equal({ at_sea[:captain].id => true, ashore[:captain].id => false }, at_sea_flags("captains"))
          assert_equal({ at_sea[:vessel].id => true, ashore[:vessel].id => false }, at_sea_flags("vessels"))
          assert_equal({ at_sea[:crew].id => true, ashore[:crew].id => false },
                       at_sea_flags("crews").slice(at_sea[:crew].id, ashore[:crew].id))
        end

        private

        def trip_assets(boat_captain)
          { vessel: create(:companies_vessel, :approved, company_profile: @company_profile),
            captain: create(:companies_crew, :approved, company_profile: @company_profile, position: boat_captain),
            crew: create(:companies_crew, :approved, company_profile: @company_profile) }
        end

        def at_sea_flags(endpoint)
          get "/api/v1/fisherman/#{endpoint}", headers: @fisherman_headers

          assert_response :ok
          response.parsed_body.fetch("data").to_h { |row| row.values_at("id", "at_sea") }
        end
      end
    end
  end
end
