class FishingGearLicenseBlueprint < Blueprinter::Base
  identifier :id

  fields :license_no, :issue_date, :expiry_date
end
