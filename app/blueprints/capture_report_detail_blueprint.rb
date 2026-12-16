class CaptureReportDetailBlueprint < Blueprinter::Base
  identifier :id

  fields :capture_report_number, :manifest_id, :zone_id, :zone_area, :longitude, :latitude, :coordinate_format,
         :capture_report_status, :capture_report_remarks, :reviewed_by_id, :reviewed_at, :created_at, :updated_at

  field(:manifest_number) { |capture_report| capture_report.manifest.manifest_number }

  field(:photo) do |capture_report|
    CaptureReportPhotoBlueprint.render_as_hash(capture_report.photo_attachment) if capture_report.photo.attached?
  end

  association :reviewed_by, blueprint: CaptureReportReviewedByBlueprint
  association :fish_capture_details, blueprint: FishCaptureDetailBlueprint
  association :fishing_gear_details, blueprint: FishingGearDetailBlueprint
end
