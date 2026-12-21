require "test_helper"

module Api
  module V1
    module Fisherman
      module Manifests
        # The capture report's single photo travels with the report's own create/update (multipart).
        class CaptureReportPhotoTest < ActionDispatch::IntegrationTest
          setup do
            @manifest = create(:manifest)
            @headers = fisherman_headers_for(@manifest, permission_codes: %w[capture_reports.list
                                                                             capture_reports.view
                                                                             capture_reports.create
                                                                             capture_reports.update])
            @path = "/api/v1/fisherman/manifests/#{@manifest.id}/capture_reports"
          end

          test "create accepts a photo sent as multipart and returns it" do
            post @path, headers: @headers, params: { capture_report: { zone_area: "1A", photo: png_upload("c.png") } }

            assert_response :created
            assert_equal ["c.png", "image/png"],
                         response.parsed_body.dig("data", "photo").values_at("filename", "content_type")
          end

          test "photo is null when the report has none" do
            report = create(:capture_report, manifest: @manifest)

            get "#{@path}/#{report.id}", headers: @headers

            assert_nil response.parsed_body.dig("data", "photo")
          end

          test "the list endpoint includes the photo too" do
            report = create(:capture_report, manifest: @manifest)
            attach_png(report, "listed.png")

            get @path, headers: @headers

            assert_equal "listed.png", response.parsed_body.dig("data", 0, "photo", "filename")
          end

          test "update replaces the photo and keeps the other fields" do
            report = create(:capture_report, manifest: @manifest, zone_area: "1A")
            attach_png(report, "old.png")

            patch "#{@path}/#{report.id}", headers: @headers,
                                           params: { capture_report: { photo: png_upload("new.png") } }

            assert_equal ["new.png", "1A"], [report.reload.photo.filename.to_s, report.zone_area]
          end

          test "update without a photo leaves the existing photo alone" do
            report = create(:capture_report, manifest: @manifest)
            attach_png(report, "keep.png")

            patch "#{@path}/#{report.id}", params: { capture_report: { zone_area: "2B" } }, headers: @headers, as: :json

            assert_equal "keep.png", report.reload.photo.filename.to_s
          end

          test "the photo bytes can be fetched through the relay with the JWT" do
            get photo_url_of_new_report, headers: @headers

            assert_equal png_bytes, response.body.b
          end

          test "a DoFi officer with the verification view permission can fetch the photo" do
            url = photo_url_of_new_report

            get url, headers: officer_headers_for(permission_codes: %w[capture_report_verifications.view])

            assert_response :ok
          end

          test "a DoFi officer without the verification view permission cannot fetch the photo" do
            url = photo_url_of_new_report

            get url, headers: officer_headers_for(permission_codes: %w[capture_reports.view])

            assert_response :forbidden
          end

          test "a fisherman from another company cannot fetch the photo" do
            url = photo_url_of_new_report
            other = fisherman_headers_for(create(:manifest), permission_codes: %w[capture_reports.view])

            get url, headers: other

            assert_includes [403, 404], response.status
          end

          test "create rejects a file that is not an image even when labelled image/png" do
            html = Rack::Test::UploadedFile.new(StringIO.new("<html><script>x</script></html>"), "image/png",
                                                original_filename: "evil.png")

            assert_no_difference("CaptureReport.count") do
              post @path, headers: @headers, params: { capture_report: { photo: html } }
            end

            assert_includes response.parsed_body["errors"], "Photo must be a JPEG, PNG, or WebP image"
          end

          test "create rejects a photo over 5 MB" do
            big = png_upload("big.png", bytes: png_bytes + ("0" * CaptureReport::MAX_PHOTO_SIZE))

            post @path, headers: @headers, params: { capture_report: { photo: big } }

            assert_response :unprocessable_content
          end

          test "update cannot change the photo of a verified report" do
            report = create(:capture_report, manifest: @manifest, capture_report_status: "verified")

            patch "#{@path}/#{report.id}", headers: @headers, params: { capture_report: { photo: png_upload } }

            assert_response :unprocessable_content
            assert_not report.reload.photo.attached?
          end

          private

          def attach_png(report, filename)
            report.photo.attach(io: StringIO.new(png_bytes), filename: filename, content_type: "image/png")
          end

          # Creates a report with a photo and returns the photo's relay url.
          def photo_url_of_new_report
            post @path, headers: @headers, params: { capture_report: { photo: png_upload } }
            response.parsed_body.dig("data", "photo", "url")
          end
        end
      end
    end
  end
end
