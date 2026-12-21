# Renders the ActiveStorage::Attachment of CaptureReport#photo. The url is the authorized relay path
# (AttachmentsController), never a storage URL: the client fetches it with its Authorization header.
class CaptureReportPhotoBlueprint < Blueprinter::Base
  field(:url) { |photo| Rails.application.routes.url_helpers.api_v1_attachment_path(photo.blob.signed_id) }
  field(:filename) { |photo| photo.filename.to_s }
  field(:content_type) { |photo| photo.blob.content_type }
  field(:byte_size) { |photo| photo.blob.byte_size }
end
