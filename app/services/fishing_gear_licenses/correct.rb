module FishingGearLicenses
  # Fixes a mistake in one license, whichever it is: waiting, in force or expired. A new license is a Renew.
  class Correct
    include Dry::Monads[:result]

    def self.call(...) = new.call(...)

    # A detail missing from attributes keeps its value.
    def call(license, attributes)
      company_profile = license.company_profile
      company_profile.with_lock do
        license.reload
        details = FishingGearLicense::DETAILS.index_with { attributes.fetch(it, license[it]) }
        record = assign(company_profile, license, details)
        record.save ? Success(license.reload) : Failure(record)
      end
    end

    private

    # The newest license is corrected through the profile, which holds a copy of it and updates the license itself.
    def assign(company_profile, license, details)
      if license == company_profile.latest_fishing_gear_license
        company_profile.fishing_gear_license_details = details
        company_profile
      else
        license.assign_attributes(details)
        license
      end
    end
  end
end
