require "test_helper"

class SmallScaleFullTimeFishermanFlowTest < ActionDispatch::IntegrationTest
  setup do
    @password = "Password123!"

    fisherman_permissions = %w[manifests.view manifests.list manifests.create manifests.update
                               capture_reports.view capture_reports.list
                               capture_reports.create capture_reports.update].map do |code|
      Permission.find_or_create_by!(code: code) { |p| p.name = code }
    end
    officer_permissions = %w[company_profiles.view company_profiles.create companies_vessel_approvals.view
                             companies_vessel_approvals.list companies_vessel_approvals.approve
                             capture_report_verifications.verify].map do |code|
      Permission.find_or_create_by!(code: code) { |p| p.name = code }
    end

    officer_role = create(:role, kind: Role::DOFI_OFFICER, name: "DoFi Officer", permissions: officer_permissions)
    @officer = create(:user, role: officer_role, position: "Administrator", unit: "HQ", username: "officer1",
                             password: @password, password_confirmation: @password)
    @officer_headers = auth_headers_for(@officer, password: @password)
    @fisherman_permissions = fisherman_permissions
  end

  test "a small-scale full-time fisherman completes the full manifest lifecycle with no Jetty approval" do
    ic_number = "01-999001"

    # 1. DoFi Officer pre-profiles the solo fisherman as an individual-shaped CompanyProfile, with
    # the fisherman themselves as the Owner contact — the same POST /api/v1/company_profiles flow
    # Commercial/Small-Scale (Company) already uses, just with company-shape fields omitted (see
    # CompanyProfile#individual?).
    post "/api/v1/admin/company_profiles",
         params: { company_profile: { registration_type: "Small - Scale (Full-Time)",
                                      owner: { full_name: "Solo Fisherman", gender: "Male",
                                               ic_no: ic_number, ic_colour: "Yellow" } } },
         headers: @officer_headers, as: :json

    assert_response :created
    company_profile_id = response.parsed_body.dig("data", "company_profile", "id")

    # 2. Flow B provisions the Owner user during Company Profile creation, ready to claim — there is
    # no Fisherman self-registration or FINS approval step.
    fisherman = User.find(response.parsed_body.dig("data", "owner_user", "id"))

    assert_equal company_profile_id, fisherman.company_profile_id
    assert_equal "claimable", fisherman.fisherman_status

    # 3. Fisherman claims and logs in via the BruneiID callback (provider verification is stubbed in this test).
    post_brunei_id_callback(ic_number:, audience: "fisherman")

    assert_response :ok
    assert_equal "active", fisherman.reload.fisherman_status
    fisherman_headers = { "Authorization" => response.headers["Authorization"] }

    # 4. Fisherman registers a vessel under their own (pre-profiled) company profile.
    post "/api/v1/fisherman/company_profiles/#{fisherman.company_profile_id}/vessels",
         params: { vessel: { vessel_name: "Solo Boat", boat_number: "BN 1234" } },
         headers: fisherman_headers, as: :json

    assert_response :created
    vessel_id = response.parsed_body.dig("data", "id")

    # 5. DoFi Officer approves the vessel — required before it can be used on a manifest.
    post "/api/v1/admin/approvals/vessels/#{vessel_id}/approve", headers: @officer_headers

    assert_response :ok

    # 6. Fisherman creates a manifest referencing the approved vessel. fisherman_category is
    # derived server-side from the company profile's registration_type, not client-submitted.
    post "/api/v1/fisherman/manifests", params: { manifest: { companies_vessel_id: vessel_id } },
                                        headers: fisherman_headers, as: :json

    assert_response :created
    manifest_data = response.parsed_body["data"]
    manifest_id = manifest_data["id"]

    assert_equal "small_scale_full_time", manifest_data["fisherman_category"]

    # 7. Port-out: small-scale skips Jetty approval entirely, advancing straight to sea.
    post "/api/v1/fisherman/manifests/#{manifest_id}/submit_port_out", headers: fisherman_headers

    assert_response :ok
    data = response.parsed_body["data"]

    assert_equal %w[submitted at_sea], [data["port_out_status"], data["manifest_status"]]

    # 8. Fisherman submits a capture report while at sea. It needs no DoFi verification, so it is verified right
    # away, yet the app still adds the gear and the catch to it in follow-up requests.
    post "/api/v1/fisherman/manifests/#{manifest_id}/capture_reports", params: { capture_report: {} },
                                                                       headers: fisherman_headers, as: :json

    assert_response :created
    report_path = "/api/v1/fisherman/manifests/#{manifest_id}/capture_reports/#{response.parsed_body.dig('data', 'id')}"

    assert_equal ["verified", nil], response.parsed_body["data"].values_at("capture_report_status", "reviewed_by")

    post "#{report_path}/fishing_gear_details", params: { fishing_gear_detail: { quantity: 1 } },
                                                headers: fisherman_headers, as: :json

    assert_response :created
    catch_row = { id: SecureRandom.uuid, fishing_gear_detail_id: response.parsed_body.dig("data", "id"),
                  dictionary_id: create(:dictionary).id, price_per_kg: 4, amount_captured_kg: 10 }
    post "#{report_path}/fish_capture_details/bulk_sync", params: { captures: [catch_row] },
                                                          headers: fisherman_headers, as: :json

    assert_response :ok
    assert FishCaptureDetail.exists?(catch_row[:id])

    # 9. Port-in: no Jetty approval and no verification left, so the manifest completes on submission.
    post "/api/v1/fisherman/manifests/#{manifest_id}/submit_port_in", headers: fisherman_headers

    assert_response :ok
    data = response.parsed_body["data"]

    assert_equal %w[submitted completed], [data["port_in_status"], data["manifest_status"]]
    assert_equal "verified", data["capture_report_overview_status"]

    # 10. The report is final now.
    patch report_path, params: { capture_report: { zone_area: "Changed" } }, headers: fisherman_headers, as: :json

    assert_response :unprocessable_content
  end

  test "a small-scale part-time fisherman maps to the small_scale_part_time category" do
    ic_number = "01-999002"

    post "/api/v1/admin/company_profiles",
         params: { company_profile: { registration_type: "Small - Scale (Part-Time)",
                                      owner: { full_name: "Part Time Fisherman", gender: "Male",
                                               ic_no: ic_number, ic_colour: "Yellow" } } },
         headers: @officer_headers, as: :json

    assert_response :created

    fisherman = User.find(response.parsed_body.dig("data", "owner_user", "id"))

    post_brunei_id_callback(ic_number:, audience: "fisherman")

    assert_response :ok
    fisherman_headers = { "Authorization" => response.headers["Authorization"] }

    post "/api/v1/fisherman/company_profiles/#{fisherman.company_profile_id}/vessels",
         params: { vessel: { vessel_name: "Part Time Boat", boat_number: "BN 5678" } },
         headers: fisherman_headers, as: :json

    assert_response :created
    vessel_id = response.parsed_body.dig("data", "id")

    post "/api/v1/admin/approvals/vessels/#{vessel_id}/approve", headers: @officer_headers

    assert_response :ok

    post "/api/v1/fisherman/manifests", params: { manifest: { companies_vessel_id: vessel_id } },
                                        headers: fisherman_headers, as: :json

    assert_response :created
    assert_equal "small_scale_part_time", response.parsed_body.dig("data", "fisherman_category")
  end

  test "a commercial fisherman still goes through Jetty Port-Out/Port-In approval, unaffected by small-scale" do
    jetty_permissions = %w[manifest_approvals.list manifest_approvals.view
                           manifest_approvals.approve manifest_approvals.request_amendment].map do |code|
      Permission.find_or_create_by!(code: code) { |p| p.name = code }
    end
    jetty_role = create(:role, kind: Role::JETTY_MANAGER, name: "Jetty Manager", permissions: jetty_permissions)
    jetty_manager = create(:user, role: jetty_role, unit: "Docks", position: "Supervisor", contact_no: "71111111",
                                  ic_number: "01-999101", password: @password, password_confirmation: @password)
    jetty_headers = auth_headers_for(jetty_manager, password: @password)

    company_profile = create(:company_profile, registration_type: "Commercial")
    fisherman_role = create(:role, :fisherman, name: "Fisherman", company_profile: company_profile,
                                               permissions: @fisherman_permissions)
    vessel = create(:companies_vessel, :approved, company_profile: company_profile)
    fisherman = create(:user, role: fisherman_role, company_profile: company_profile, ic_number: "01-999102",
                              registration_type: "Commercial", password: @password,
                              password_confirmation: @password)
    fisherman_headers = auth_headers_for(fisherman, password: @password)

    post "/api/v1/fisherman/manifests", params: { manifest: { companies_vessel_id: vessel.id } },
                                        headers: fisherman_headers, as: :json

    assert_response :created
    manifest_data = response.parsed_body["data"]

    assert_equal "commercial", manifest_data["fisherman_category"]
    manifest_id = manifest_data["id"]

    post "/api/v1/fisherman/manifests/#{manifest_id}/submit_port_out", headers: fisherman_headers

    assert_response :ok
    data = response.parsed_body["data"]
    # Commercial waits for Jetty approval — it must NOT jump straight to at_sea like small-scale does.
    assert_equal %w[pending awaiting_port_out_approval], [data["port_out_status"], data["manifest_status"]]

    post "/api/v1/admin/approvals/manifests/#{manifest_id}/approve_port_out", headers: jetty_headers

    assert_response :ok
    data = response.parsed_body["data"]

    assert_equal %w[approved at_sea], [data["port_out_status"], data["manifest_status"]]
  end
end
