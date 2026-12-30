module CompanyProfiles
  # The profiles an imported license sheet refers to: by ROCBN number, or by the owner's IC number, since individual
  # fishermen have no ROCBN. Contacts are preloaded so the caller can tell which IC number found which profile.
  class ForLicenseRowsQuery
    # The SQL form of IcNumbers::Normalize.
    NORMALIZED_IC_NO = "UPPER(REGEXP_REPLACE(company_profile_contacts.ic_no, '[^a-zA-Z0-9]', '', 'g'))".freeze

    # ic_nos must be normalized.
    def self.call(scope:, rocbn_nos:, ic_nos:)
      scope.where(rocbn_no: rocbn_nos).or(scope.where(id: owned_profile_ids(ic_nos))).preload(:contacts)
    end

    def self.owned_profile_ids(ic_nos)
      CompanyProfileContact.kept.where(designation: "Owner").where("#{NORMALIZED_IC_NO} IN (?)", ic_nos)
                           .select(:company_profile_id)
    end
    private_class_method :owned_profile_ids
  end
end
