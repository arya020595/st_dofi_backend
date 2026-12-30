require "test_helper"

module Api
  module V1
    module Approvals
      class FishingGearsControllerTest < ActionDispatch::IntegrationTest
        setup do
          @password = "Password123!"

          admin_permissions = %w[view list approve request_amendment deactivate reactivate].map do |action|
            Permission.find_or_create_by!(code: "companies_vessel_approvals.#{action}") do |p|
              p.name = "Approvals - #{action}"
            end
          end
          @admin_role = create(:role, kind: Role::DOFI_OFFICER, permissions: admin_permissions)
          @no_access_role = create(:role)

          @admin = create(:user, role: @admin_role, position: "Administrator", unit: "HQ",
                                 password: @password, password_confirmation: @password)
          @plain_user = create(:user, role: @no_access_role, password: @password, password_confirmation: @password)
          @gear = create(:companies_fishing_gear)

          @admin_headers = auth_headers_for(@admin, password: @password)
          @plain_headers = auth_headers_for(@plain_user, password: @password)
        end

        test "index requires the list/view permission" do
          get "/api/v1/admin/approvals/fishing_gears", headers: @plain_headers

          assert_response :forbidden

          get "/api/v1/admin/approvals/fishing_gears", headers: @admin_headers

          assert_response :ok
        end

        test "approve transitions the company fishing gear from pending to approved" do
          post "/api/v1/admin/approvals/fishing_gears/#{@gear.id}/approve", headers: @admin_headers

          assert_response :ok
          assert_equal "approved", @gear.reload.approval_status
        end

        test "request_amendment records the remarks and moves the gear to amendment_required" do
          post "/api/v1/admin/approvals/fishing_gears/#{@gear.id}/request_amendment",
               params: { remarks: "Quantity looks wrong" }, headers: @admin_headers, as: :json

          assert_response :ok
          assert_equal "amendment_required", @gear.reload.approval_status
        end

        test "deactivate switches the gear off without touching its approval or its company's" do
          @gear.update!(approval_status: "approved")
          @gear.company_profile.update!(approval_status: "approved")

          post "/api/v1/admin/approvals/fishing_gears/#{@gear.id}/deactivate", headers: @admin_headers

          assert_equal [200, false], [response.status, response.parsed_body.dig("data", "active")]
          assert_equal [false, "approved"], @gear.reload.values_at(:active, :approval_status)
          assert_equal "approved", @gear.company_profile.reload.approval_status
        end

        test "reactivate switches the gear back on" do
          @gear.update!(active: false)

          post "/api/v1/admin/approvals/fishing_gears/#{@gear.id}/reactivate", headers: @admin_headers

          assert_equal [200, true], [response.status, response.parsed_body.dig("data", "active")]
          assert_predicate @gear.reload, :active?
        end

        test "deactivate and reactivate each require their own permission" do
          approve = Permission.find_by!(code: "companies_vessel_approvals.approve")
          approver = create(:user, role: create(:role, permissions: [approve]),
                                   password: @password, password_confirmation: @password)
          headers = auth_headers_for(approver, password: @password)

          %w[deactivate reactivate].each do |action|
            post "/api/v1/admin/approvals/fishing_gears/#{@gear.id}/#{action}", headers: headers

            assert_response :forbidden
          end

          assert_predicate @gear.reload, :active?
        end
      end
    end
  end
end
