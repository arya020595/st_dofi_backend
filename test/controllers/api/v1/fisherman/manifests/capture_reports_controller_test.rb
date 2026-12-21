require "test_helper"

module Api
  module V1
    module Fisherman
      module Manifests
        class CaptureReportsControllerTest < ActionDispatch::IntegrationTest
          setup do
            @manifest = create(:manifest)
            @headers = fisherman_headers_for(@manifest,
                                             permission_codes: %w[capture_reports.list capture_reports.view
                                                                  capture_reports.create capture_reports.update])
          end

          test "create adds a capture report to the manifest" do
            zone = create(:zone)
            params = { capture_report: { zone_id: zone.id, zone_area: "Zone 1A", longitude: 114.9, latitude: 4.9 } }

            assert_difference("CaptureReport.count", 1) do
              post "/api/v1/fisherman/manifests/#{@manifest.id}/capture_reports", params: params,
                                                                                  headers: @headers, as: :json
            end

            assert_response :created
          end

          test "update modifies the capture report" do
            report = create(:capture_report, manifest: @manifest)

            patch "/api/v1/fisherman/manifests/#{@manifest.id}/capture_reports/#{report.id}",
                  params: { capture_report: { zone_area: "Zone 2B" } }, headers: @headers, as: :json

            assert_response :ok
            assert_equal "Zone 2B", report.reload.zone_area
          end

          test "create keeps decimal coordinates at full precision" do
            post "/api/v1/fisherman/manifests/#{@manifest.id}/capture_reports",
                 params: { capture_report: { latitude: "4.94550123", longitude: "114.94600456" } },
                 headers: @headers, as: :json

            assert_response :created
            assert_equal %w[4.94550123 114.94600456],
                         response.parsed_body["data"].values_at("latitude", "longitude")
          end

          test "create rejects coordinates sent as DMS text" do
            assert_no_difference("CaptureReport.count") do
              post "/api/v1/fisherman/manifests/#{@manifest.id}/capture_reports",
                   params: { capture_report: { latitude: "4° 56' 43.8\" N", longitude: "114° 56' 45.6\" E" } },
                   headers: @headers, as: :json
            end

            assert_response :unprocessable_content
            assert_equal ["Latitude is not a number", "Longitude is not a number"], response.parsed_body["errors"]
          end

          test "create rejects out-of-range coordinates" do
            post "/api/v1/fisherman/manifests/#{@manifest.id}/capture_reports",
                 params: { capture_report: { latitude: 90.5, longitude: 552.093759 } }, headers: @headers, as: :json

            assert_response :unprocessable_content
            assert_equal ["Latitude must be in -90..90", "Longitude must be in -180..180"],
                         response.parsed_body["errors"]
          end

          test "update rejects DMS text whose degrees equal the stored value" do
            report = create(:capture_report, manifest: @manifest, latitude: 4)

            patch "/api/v1/fisherman/manifests/#{@manifest.id}/capture_reports/#{report.id}",
                  params: { capture_report: { latitude: "4° 5' 0\" N" } }, headers: @headers, as: :json

            assert_response :unprocessable_content
            assert_equal ["Latitude is not a number"], response.parsed_body["errors"]
          end

          test "create remembers the DMS input mode next to the decimal coordinates" do
            post "/api/v1/fisherman/manifests/#{@manifest.id}/capture_reports",
                 params: { capture_report: { latitude: "4.94550000", longitude: "114.94600000",
                                             coordinate_format: "dms" } },
                 headers: @headers, as: :json

            assert_response :created
            assert_equal %w[4.9455 114.946 dms],
                         response.parsed_body["data"].values_at("latitude", "longitude", "coordinate_format")
          end

          test "create without coordinate_format defaults to dd" do
            post "/api/v1/fisherman/manifests/#{@manifest.id}/capture_reports",
                 params: { capture_report: { latitude: "4.9455" } }, headers: @headers, as: :json

            assert_response :created
            assert_equal "dd", response.parsed_body.dig("data", "coordinate_format")
          end

          test "update without coordinate_format keeps the saved one" do
            report = create(:capture_report, manifest: @manifest, coordinate_format: "dms")

            patch "/api/v1/fisherman/manifests/#{@manifest.id}/capture_reports/#{report.id}",
                  params: { capture_report: { latitude: "4.9" } }, headers: @headers, as: :json

            assert_response :ok
            assert_equal "dms", response.parsed_body.dig("data", "coordinate_format")
          end

          test "update can switch the input mode" do
            report = create(:capture_report, manifest: @manifest, coordinate_format: "dms")

            patch "/api/v1/fisherman/manifests/#{@manifest.id}/capture_reports/#{report.id}",
                  params: { capture_report: { coordinate_format: "dd" } }, headers: @headers, as: :json

            assert_response :ok
            assert_equal "dd", report.reload.coordinate_format
          end

          test "show and index return coordinate_format" do
            report = create(:capture_report, manifest: @manifest, coordinate_format: "dms")

            get "/api/v1/fisherman/manifests/#{@manifest.id}/capture_reports/#{report.id}", headers: @headers

            assert_equal "dms", response.parsed_body.dig("data", "coordinate_format")

            get "/api/v1/fisherman/manifests/#{@manifest.id}/capture_reports", headers: @headers

            assert_equal ["dms"], response.parsed_body["data"].pluck("coordinate_format")
          end

          test "show includes reviewed_by details" do
            reviewer = create(:user, unit: "Lumut Port", position: "Jetty Supervisor")
            report = create(:capture_report, manifest: @manifest, reviewed_by: reviewer, reviewed_at: Time.current)

            get "/api/v1/fisherman/manifests/#{@manifest.id}/capture_reports/#{report.id}", headers: @headers

            assert_response :ok
            assert_equal reviewer.id, response.parsed_body.dig("data", "reviewed_by", "id")
            assert_equal [report.reload.capture_report_number, @manifest.manifest_number],
                         response.parsed_body.fetch("data").values_at("capture_report_number", "manifest_number")
          end
        end
      end
    end
  end
end
