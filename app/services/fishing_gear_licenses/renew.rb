module FishingGearLicenses
  # Registers a company's next license. Officers see it at once, the fisherman once the current one has expired
  # (CompanyProfile#current_fishing_gear_license). Fixing a typo is not a renewal: that is FishingGearLicenses::Correct.
  class Renew
    include Dry::Monads[:result]

    def self.call(...) = new.call(...)

    def call(company_profile, attributes)
      company_profile.with_lock do
        company_profile.fishing_gear_license_details = attributes
        renewable?(company_profile) ? Success(register(company_profile)) : Failure(company_profile)
      end
    end

    private

    def renewable?(company_profile)
      company_profile.validate
      require_details(company_profile)
      require_later_expiry(company_profile)
      if company_profile.fishing_gear_license_renewal_pending?
        company_profile.errors.add(:base, "A renewed license is already waiting for the current one to expire")
      end
      company_profile.errors.empty?
    end

    # Individual registration types may have no license, but a renewal always needs all of it.
    def require_details(company_profile)
      CompanyProfile::FISHING_GEAR_LICENSE_COLUMNS.each_value do |name|
        next if company_profile[name].present? || company_profile.errors.added?(name, :blank)

        company_profile.errors.add(name, :blank)
      end
    end

    def require_later_expiry(company_profile)
      previous = company_profile.license_expiry_date_in_database
      renewed = company_profile.license_expiry_date
      return if previous.nil? || renewed.nil? || renewed > previous
      return if company_profile.errors.added?(:license_expiry_date, FishingGearLicense::NOT_AFTER_PREVIOUS)

      company_profile.errors.add(:license_expiry_date, FishingGearLicense::NOT_AFTER_PREVIOUS)
    end

    # The row comes first: saving the profile would otherwise correct the previous license instead.
    def register(company_profile)
      license = company_profile.fishing_gear_licenses.create!(company_profile.fishing_gear_license_details)
      company_profile.save!
      license
    end
  end
end
