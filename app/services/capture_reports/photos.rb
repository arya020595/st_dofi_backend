module CaptureReports
  # The report's photo arrives as an uploaded file inside the create/update attributes. It is uploaded to storage
  # first, before the report is locked or saved (same reasoning as Dictionaries::Update: a storage failure must not
  # leave a half-saved record), and the resulting blob replaces the file in the attributes. The blob's content type
  # is detected from its bytes, so the model's own validation sees the real type, not the client's claim. A storage
  # failure raises and is answered with a 422 by ApplicationController.
  module Photos
    def self.upload(attributes)
      photo = attributes[:photo]
      return attributes if photo.blank?
      return attributes.except(:photo) unless photo.respond_to?(:original_filename)

      attributes.merge(photo: Attachments::UploadFromParam.call(photo))
    end
  end
end
