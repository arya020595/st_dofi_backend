require "test_helper"

module Api
  module V1
    module CompanyProfiles
      # rubocop:disable Metrics/ClassLength, Minitest/MultipleAssertions
      class FishingGearLicensesControllerTest < ActionDispatch::IntegrationTest
        PASSWORD = "Password123!".freeze

        setup do
          @profile = create(:company_profile).reload
          @old_number = @profile.fisherman_card_no
          @officer = create(:user, :officer_shaped,
                            role: create(:role, kind: Role::DOFI_OFFICER, permissions: profile_permissions),
                            password: PASSWORD, password_confirmation: PASSWORD)
          @headers = auth_headers_for(@officer, password: PASSWORD)
          @url = "/api/v1/admin/company_profiles/#{@profile.id}"
        end

        test "create renews the license and records who did it" do
          post "#{@url}/fishing_gear_licenses", params: { fishing_gear_license: renewal }, headers: @headers, as: :json

          assert_response :created
          assert_equal %w[expiry_date id issue_date license_no], response.parsed_body["data"].keys.sort
          assert_equal @officer, @profile.fishing_gear_licenses.find(response.parsed_body.dig("data", "id"))
                                         .audits.first.user
        end

        test "create reports why a renewal is refused" do
          post "#{@url}/fishing_gear_licenses", params: { fishing_gear_license: renewal.merge(license_no: "") },
                                                headers: @headers, as: :json

          assert_response :unprocessable_content
          assert_equal ["Fishing Gear License No. can't be blank"], response.parsed_body["errors"]
        end

        test "index lists only expired licenses, newest first" do
          create(:fishing_gear_license, company_profile: @profile, license_no: "OLDER",
                                        expiry_date: 2.years.ago)
          create(:fishing_gear_license, company_profile: @profile, license_no: "OLD")
          create(:fishing_gear_license)

          get "#{@url}/fishing_gear_licenses", headers: @headers

          assert_response :ok
          assert_equal %w[OLD OLDER], response.parsed_body["data"].pluck("license_no")
        end

        test "bulk_renew saves the good rows and returns the failed ones as sent" do
          good = renewal.merge(rocbn_no: @profile.rocbn_no)
          bad = { owner_ic_no: "01-999999", license_no: "FGL-104", issue_date: "soon", expiry_date: "2027-12-31" }

          post bulk_url, params: { licenses: [good, bad] }, headers: @headers, as: :json

          assert_response :ok
          assert_equal({ "renewed_count" => 1, "skipped_count" => 0, "failed_count" => 1,
                         "failed_rows" => [{ "row_index" => 1, "rocbn_no" => nil, **bad.stringify_keys,
                                             "errors" => ["No company profile was found with this owner IC No."] }] },
                       response.parsed_body["data"])
          assert_equal "FGL-NEW", @profile.reload.fisherman_card_no
        end

        test "bulk_renew with dry_run saves nothing" do
          post bulk_url, params: { dry_run: true, licenses: [renewal.merge(rocbn_no: @profile.rocbn_no)] },
                         headers: @headers, as: :json

          assert_response :ok
          assert_equal 1, response.parsed_body.dig("data", "renewed_count")
          assert_equal @old_number, @profile.reload.fisherman_card_no
        end

        test "bulk_renew refuses too many rows" do
          post bulk_url, params: { licenses: Array.new(1001) { renewal } }, headers: @headers, as: :json

          assert_response :unprocessable_content
          assert_equal ["At most 1000 rows can be imported at once"], response.parsed_body["errors"]
        end

        test "every action needs its permission" do
          user = create(:user, :jetty_manager_shaped, role: create(:role, kind: Role::JETTY_MANAGER),
                                                      password: PASSWORD, password_confirmation: PASSWORD)
          headers = auth_headers_for(user, password: PASSWORD)

          get "#{@url}/fishing_gear_licenses", headers: headers

          assert_response :forbidden

          post "#{@url}/fishing_gear_licenses", params: { fishing_gear_license: renewal }, headers: headers, as: :json

          assert_response :forbidden

          post bulk_url, params: { licenses: [renewal] }, headers: headers, as: :json

          assert_response :forbidden

          patch "#{@url}/fishing_gear_licenses/#{@profile.latest_fishing_gear_license.id}",
                params: { fishing_gear_license: renewal }, headers: headers, as: :json

          assert_response :forbidden
        end

        test "an officer's edit corrects the newest license without adding one" do
          assert_no_difference("FishingGearLicense.count") do
            patch @url, params: { company_profile: { fisherman_card_no: "FIXED" } }, headers: @headers, as: :json
          end

          assert_response :ok
          assert_equal "FIXED", @profile.current_fishing_gear_license.license_no
        end

        test "an officer sees the newest license and the one in force" do
          ::FishingGearLicenses::Renew.call(@profile, renewal).value!

          get @url, headers: @headers

          assert_equal "FGL-NEW", response.parsed_body.dig("data", "fisherman_card_no")
          assert_equal @old_number, response.parsed_body.dig("data", "current_fishing_gear_license", "license_no")

          get "/api/v1/admin/company_profiles", params: { q: { id_eq: @profile.id } }, headers: @headers

          assert_equal @old_number,
                       response.parsed_body.dig("data", 0, "current_fishing_gear_license", "license_no")
        end

        test "a profile without a license has no license in force" do
          profile = create(:company_profile, :individual, fisherman_card_no: nil, issue_date: nil,
                                                          license_expiry_date: nil)

          get "/api/v1/admin/company_profiles/#{profile.id}", headers: @headers

          assert_response :ok
          assert_nil response.parsed_body["data"].fetch("current_fishing_gear_license")
        end

        test "update corrects one license, which the fisherman sees at once" do
          current = @profile.latest_fishing_gear_license
          ::FishingGearLicenses::Renew.call(@profile, renewal).value!

          patch "#{@url}/fishing_gear_licenses/#{current.id}",
                params: { fishing_gear_license: { license_no: "FIXED" } }, headers: @headers, as: :json

          assert_response :ok
          assert_equal "FIXED", response.parsed_body.dig("data", "license_no")
          assert_equal "FIXED", number_seen_by_fisherman

          patch "#{@url}/fishing_gear_licenses/#{current.id}",
                params: { fishing_gear_license: { license_no: "" } }, headers: @headers, as: :json

          assert_response :unprocessable_content
          assert_equal ["Fishing Gear License No. can't be blank"], response.parsed_body["errors"]
        end

        test "update does not find another company's license" do
          other = create(:company_profile).latest_fishing_gear_license

          patch "#{@url}/fishing_gear_licenses/#{other.id}",
                params: { fishing_gear_license: { license_no: "FIXED" } }, headers: @headers, as: :json

          assert_response :not_found
        end

        test "the edit form renews when the issue date is after the stored expiry date" do
          expiry_date = @profile.license_expiry_date

          assert_difference("FishingGearLicense.count", 1) do
            edit_license(fisherman_card_no: "NEXT", issue_date: expiry_date + 1,
                         license_expiry_date: expiry_date + 1.year)
          end

          assert_response :ok
          assert_equal "NEXT", response.parsed_body.dig("data", "fisherman_card_no")
          assert_equal @old_number, number_seen_by_fisherman
          travel_to(expiry_date.in_time_zone(FishingGearLicense::TIME_ZONE).noon) do
            assert_equal @old_number, @profile.reload.current_fishing_gear_license.license_no
          end
          travel_to((expiry_date + 1).in_time_zone(FishingGearLicense::TIME_ZONE)) do
            assert_equal "NEXT", number_seen_by_fisherman
          end
        end

        test "the edit form corrects when the issue date is not after the stored expiry date" do
          expiry_date = @profile.license_expiry_date

          assert_no_difference("FishingGearLicense.count") do
            edit_license(fisherman_card_no: "FIXED", issue_date: expiry_date, license_expiry_date: expiry_date + 1.year)
          end

          assert_response :ok
          assert_equal "FIXED", number_seen_by_fisherman
        end

        test "a refused renewal in the edit form saves nothing" do
          name = @profile.company_name
          ::FishingGearLicenses::Renew.call(@profile, renewal).value!

          edit_license(company_name: "Renamed", issue_date: 2.years.from_now.to_date,
                       license_expiry_date: 3.years.from_now.to_date)

          assert_response :unprocessable_content
          assert_equal [name, "FGL-NEW"], @profile.reload.values_at(:company_name, :fisherman_card_no)
        end

        test "the edit form keeps the newest license after the previous one" do
          previous = @profile.license_expiry_date
          ::FishingGearLicenses::Renew.call(@profile, renewal).value!

          edit_license(issue_date: Date.current, license_expiry_date: previous)

          assert_response :unprocessable_content
          assert_equal ["Fishing Gear License Expiry Date must be later than the previous license's expiry date"],
                       response.parsed_body["errors"]
        end

        test "an expiry date before today is refused, but an expired profile stays editable" do
          @profile.update_columns(license_expiry_date: 1.week.ago) # rubocop:disable Rails/SkipsModelValidations
          patch @url, params: { company_profile: { company_name: "Renamed" } }, headers: @headers, as: :json

          assert_response :ok

          patch @url, params: { company_profile: { license_expiry_date: FishingGearLicense.today - 1 } },
                      headers: @headers, as: :json

          assert_response :unprocessable_content

          patch @url, params: { company_profile: { license_expiry_date: FishingGearLicense.today } },
                      headers: @headers, as: :json

          assert_response :ok
        end

        test "the fisherman keeps seeing the license in force and cannot change it" do
          ::FishingGearLicenses::Renew.call(@profile, renewal).value!
          headers = fisherman_headers
          url = "/api/v1/fisherman/company_profiles"

          get url, headers: headers

          assert_equal [@old_number], response.parsed_body["data"].pluck("fisherman_card_no")

          get "#{url}/#{@profile.id}", headers: headers

          assert_equal @old_number, response.parsed_body.dig("data", "fisherman_card_no")
          assert_not response.parsed_body["data"].key?("current_fishing_gear_license")

          patch "#{url}/#{@profile.id}", headers: headers, as: :json,
                                         params: { company_profile: { fisherman_card_no: @old_number } }

          assert_response :ok
          assert_equal @old_number, response.parsed_body.dig("data", "fisherman_card_no")
          assert_equal "FGL-NEW", @profile.reload.fisherman_card_no
        end

        private

        def bulk_url = "/api/v1/admin/company_profiles/bulk_renew_licenses"

        def edit_license(attributes)
          patch @url, params: { company_profile: attributes }, headers: @headers, as: :json
        end

        def number_seen_by_fisherman
          @fisherman ||= create_fisherman
          get "/api/v1/fisherman/company_profiles/#{@profile.id}",
              headers: auth_headers_for(@fisherman, password: PASSWORD)
          response.parsed_body.dig("data", "fisherman_card_no")
        end

        def renewal
          { license_no: "FGL-NEW", issue_date: 6.months.from_now.to_date,
            expiry_date: 18.months.from_now.to_date }
        end

        def profile_permissions
          %w[list view create update].map do |action|
            Permission.find_or_create_by!(code: "company_profiles.#{action}") { it.name = "Profiling - #{action}" }
          end
        end

        def fisherman_headers = auth_headers_for(create_fisherman, password: PASSWORD)

        def create_fisherman
          create(:user, :fins_governed_fisherman, company_profile: @profile, fisherman_status: "active",
                                                  claimed_at: Time.current, brunei_id_verified_at: Time.current,
                                                  password: PASSWORD, password_confirmation: PASSWORD)
        end
      end
      # rubocop:enable Metrics/ClassLength, Minitest/MultipleAssertions
    end
  end
end
