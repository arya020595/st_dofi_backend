class CompaniesCrewBlueprint < Blueprinter::Base
  identifier :id

  fields :crew_name, :date_of_birth, :ic_number, :passport_number, :employment_type, :visa_expiry_date,
         :position_id, :nationality, :gender, :status,
         :foreign_worker_license_no, :foreign_worker_license_start_date, :foreign_worker_license_end_date,
         :approval_status, :amendment_remarks, :company_profile_id, :discarded_at, :created_at, :updated_at

  association :position, blueprint: PositionBlueprint

  # The fisherman's Port-Out pickers. `at_sea` rows are listed but can't be selected; see Manifests::CheckAvailability.
  view :picker do
    field(:at_sea) { |crew, options| options.fetch(:at_sea_ids).include?(crew.id) }
  end
end
