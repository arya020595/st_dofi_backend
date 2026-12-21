module Manifests
  # The crew keys a manifest create/update accepts, shared by the fisherman and the admin approvals controllers.
  # Registered crew details always come from the approved master record.
  module CrewParams
    PERMITTED = {
      crew_ids: [],
      registered_crew: [%i[companies_crew_id]],
      ad_hoc_crew: [%i[crew_name employment_type ic_number passport_number visa_expiry_date
                       position nationality date_of_birth]]
    }.freeze
  end
end
