class CompanyProfileDetailBlueprint < Blueprinter::Base
  identifier :id

  fields :profile_number, :registration_type, :company_name, :company_address, :mailing_address, :rocbn_no, :contact_no,
         :district, :mukim, :village, :full_address, :fisherman_card_no, :issue_date,
         :license_expiry_date, :worker_quota, :dofi_registration_no, :approval_status, :profiling_status,
         :amendment_remarks, :approved_at, :approved_by, :date_approval, :created_at, :updated_at

  association :owner_profile, blueprint: CompanyProfileContactBlueprint, &:owner_contact
  association :admin_profile, blueprint: CompanyProfileContactBlueprint, &:admin_contact
  # The license columns above hold the newest license, which may still be waiting for this one to expire.
  association :current_fishing_gear_license, blueprint: FishingGearLicenseBlueprint

  # The license in force instead of the newest one, so a renewal stays hidden until the current license has expired.
  # A profile without license history falls back to its own columns.
  view :fisherman do
    exclude :current_fishing_gear_license

    CompanyProfile::FISHING_GEAR_LICENSE_COLUMNS.each do |name, column|
      field(column) { |profile| (profile.current_fishing_gear_license || profile.fishing_gear_license_details)[name] }
    end
  end
end
