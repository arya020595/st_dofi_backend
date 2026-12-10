module Manifests
  # The crew keys a manifest create/update accepts, shared by the fisherman and the admin approvals controllers.
  # registered_crew picks approved companies_crews; only the per-trip fields below are taken from the request,
  # identity data (name, IC, DOB, nationality, position) always comes from the approved record.
  module CrewParams
    PERMITTED = {
      crew_ids: [],
      registered_crew: [%i[companies_crew_id employment_type passport_number passport_expiry_date]],
      ad_hoc_crew: [%i[crew_name employment_type ic_number passport_number passport_expiry_date
                       position nationality date_of_birth]]
    }.freeze
  end
end
