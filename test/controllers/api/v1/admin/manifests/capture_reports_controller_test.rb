require "test_helper"

module Api
  module V1
    module Admin
      module Manifests
        class CaptureReportsControllerTest < ActionDispatch::IntegrationTest
          setup do
            @manifest = create(:manifest)
          end

          test "index and show include the report's photo for the reviewing officer" do
            report = create(:capture_report, manifest: @manifest)
            report.photo.attach(io: StringIO.new(png_bytes), filename: "catch.png", content_type: "image/png")
            headers = officer_headers_for(permission_codes: %w[capture_report_verifications.list
                                                               capture_report_verifications.view])

            get "/api/v1/admin/manifests/#{@manifest.id}/capture_reports", headers: headers
            listed = response.parsed_body.dig("data", 0, "photo", "filename")

            get "/api/v1/admin/manifests/#{@manifest.id}/capture_reports/#{report.id}", headers: headers

            assert_equal ["catch.png", "catch.png"], [listed, response.parsed_body.dig("data", "photo", "filename")]
          end

          test "verify with only the plain capture_reports permission is forbidden" do
            report = create(:capture_report, manifest: @manifest)
            headers = officer_headers_for(permission_codes: %w[capture_reports.view capture_reports.list])

            post "/api/v1/admin/manifests/#{@manifest.id}/capture_reports/#{report.id}/verify", headers: headers

            assert_response :forbidden
          end

          test "verify with the verification permission marks the report verified" do
            report = create(:capture_report, manifest: @manifest)
            role = create_role_with_permissions(
              kind: Role::DOFI_OFFICER,
              permission_codes: %w[capture_report_verifications.list capture_report_verifications.view
                                   capture_report_verifications.verify
                                   capture_report_verifications.request_amendment],
              name: "DoFi Officer"
            )
            officer = create(:user, role: role, position: "Administrator", unit: "HQ",
                                    username: "officer_#{SecureRandom.hex(4)}",
                                    password: MANIFEST_SUB_RESOURCE_TEST_PASSWORD,
                                    password_confirmation: MANIFEST_SUB_RESOURCE_TEST_PASSWORD)
            headers = auth_headers_for(officer, password: MANIFEST_SUB_RESOURCE_TEST_PASSWORD)

            post "/api/v1/admin/manifests/#{@manifest.id}/capture_reports/#{report.id}/verify", headers: headers

            assert_response :ok
            assert_equal "verified", report.reload.capture_report_status
            assert_equal officer.id, response.parsed_body.dig("data", "reviewed_by", "id")
          end

          test "request_amendment stores the remarks" do
            report = create(:capture_report, manifest: @manifest)
            headers = officer_headers_for(
              permission_codes: %w[capture_report_verifications.list capture_report_verifications.view
                                   capture_report_verifications.verify
                                   capture_report_verifications.request_amendment]
            )

            post "/api/v1/admin/manifests/#{@manifest.id}/capture_reports/#{report.id}/request_amendment",
                 params: { remarks: "Fishing gear section invalid" }, headers: headers, as: :json

            assert_response :ok
            report.reload

            assert_equal "needs_amendment", report.capture_report_status
            assert_equal "Fishing gear section invalid", report.capture_report_remarks
          end

          test "request_amendment remains available after commercial port-in approval" do
            @manifest.update!(fisherman_category: "commercial")
            ::Manifests::SubmitPortOut.call(@manifest, actor: nil).value!
            ::Manifests::ApprovePortOut.call(@manifest, actor: nil).value!
            report = create(:capture_report, manifest: @manifest)
            ::Manifests::SubmitPortIn.call(@manifest, actor: nil).value!
            ::Manifests::ApprovePortIn.call(@manifest, actor: nil).value!
            headers = officer_headers_for(
              permission_codes: %w[capture_report_verifications.list capture_report_verifications.view
                                   capture_report_verifications.request_amendment]
            )

            post "/api/v1/admin/manifests/#{@manifest.id}/capture_reports/#{report.id}/request_amendment",
                 params: { remarks: "Correct the catch quantity" }, headers: headers, as: :json

            assert_response :ok
            assert_equal "needs_amendment", report.reload.capture_report_status
            assert_equal "capture_report_submitted", @manifest.reload.manifest_status
          end

          test "index lists capture reports for the manifest" do
            reviewer = create(:user)
            create(:capture_report, manifest: @manifest, reviewed_by: reviewer, reviewed_at: Time.current)
            headers = officer_headers_for(
              permission_codes: %w[capture_report_verifications.list capture_report_verifications.view]
            )

            get "/api/v1/admin/manifests/#{@manifest.id}/capture_reports", headers: headers

            assert_response :ok
            assert_equal 1, response.parsed_body["data"].size
            assert_equal reviewer.id, response.parsed_body.dig("data", 0, "reviewed_by", "id")
          end

          test "show includes the capture report and manifest numbers" do
            report = create(:capture_report, manifest: @manifest)
            headers = officer_headers_for(
              permission_codes: %w[capture_report_verifications.list capture_report_verifications.view]
            )

            get "/api/v1/admin/manifests/#{@manifest.id}/capture_reports/#{report.id}", headers: headers

            assert_response :ok
            assert_equal [report.reload.capture_report_number, @manifest.manifest_number],
                         response.parsed_body.fetch("data").values_at("capture_report_number", "manifest_number")
          end
        end
      end
    end
  end
end
