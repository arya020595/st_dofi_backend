module CompanyProfiles
  class Update
    include Dry::Monads[:result, :do]
    include Fisherman::AuditedOperation

    def self.call(...) = new.call(...)

    def call(company_profile, attributes, updated_by:)
      company_profile.with_lock do
        yield update_profile(company_profile, attributes, updated_by)
        yield sync_owner_contact(company_profile, attributes[:owner], updated_by)
        yield sync_admin_contact(company_profile, attributes[:admin], updated_by)
      end
      Success(company_profile.reload)
    end

    private

    # Only officers set the license. A fisherman sees the license in force, so sending it back would overwrite a
    # renewal that is waiting.
    def update_profile(company_profile, attributes, updated_by)
      officer = updated_by.dofi_officer_platform?
      renewal = officer && license_renewal?(company_profile, attributes)
      ignored = officer && !renewal ? [] : CompanyProfile::FISHING_GEAR_LICENSE_COLUMNS.values
      return Failure(company_profile) unless company_profile.update(attributes.except(:owner, :admin, *ignored))

      renewal ? renew_license(company_profile, attributes) : Success(company_profile)
    end

    # The edit form sends a renewal and a corrected typo in the same fields. A license issued after the stored one has
    # expired is a new one, so it must not overwrite the license the fisherman still uses.
    def license_renewal?(company_profile, attributes)
      issue_date = CompanyProfile.type_for_attribute(:issue_date).cast(attributes[:issue_date])
      expiry_date = company_profile.license_expiry_date
      issue_date.present? && expiry_date.present? && issue_date > expiry_date
    end

    def renew_license(company_profile, attributes)
      details = CompanyProfile::FISHING_GEAR_LICENSE_COLUMNS.transform_values do |column|
        attributes.fetch(column, company_profile[column])
      end
      ::FishingGearLicenses::Renew.call(company_profile, details)
    end

    def sync_owner_contact(company_profile, attributes, updated_by)
      return Success(nil) if attributes.blank?

      contact = company_profile.owner_contact
      return Failure(:owner_contact_not_found) if contact.nil?

      sync_contact(company_profile, contact, "Owner", attributes, updated_by)
    end

    def sync_admin_contact(company_profile, attributes, updated_by)
      return Success(nil) if attributes.blank?

      sync_contact(company_profile, company_profile.admin_contact, "Admin", attributes, updated_by)
    end

    def sync_contact(company_profile, contact, designation, attributes, updated_by)
      return create_contact(company_profile, designation, attributes, updated_by) if contact.nil?

      contact_user = contact.users.kept.first
      return update_and_provision_contact(company_profile, contact, attributes, updated_by) if contact_user.nil?
      # The edit form resubmits the whole owner/admin block even when only profile fields changed.
      # Re-syncing an identical contact would needlessly revoke a claimed identity (or be rejected).
      return Success(nil) unless contact_changed?(contact, attributes)
      return replace_claimed_contact(contact, attributes, updated_by) if contact_user.claimed_at.present?

      update_provisioned_contact(contact, attributes, updated_by)
    end

    def contact_changed?(contact, attributes)
      attributes.to_h.any? do |field, value|
        normalized_contact_value(field, contact[field]) != normalized_contact_value(field, value)
      end
    end

    def normalized_contact_value(field, value)
      field.to_s == "ic_no" ? IcNumbers::Normalize.call(value) : value.to_s.strip
    end

    # A claimed identity has already been verified via BruneiID for the OLD data — overwriting it in
    # place would leave the record claiming verification for data BruneiID never actually verified.
    # Instead: revoke the old (now-incorrect) identity so it can no longer log in, and provision a
    # fresh, unclaimed contact + user for the corrected identity to claim.
    def replace_claimed_contact(contact, attributes, updated_by)
      Fisherman::ReplaceCompanyContact.call(
        old_contact: contact,
        new_contact_attributes: attributes,
        actor: updated_by,
        reason: "Company profile update"
      )
    end

    def update_provisioned_contact(contact, attributes, updated_by)
      Fisherman::UpdateProvisionalContact.call(
        contact: contact,
        attributes: attributes,
        actor: updated_by,
        reason: "Company profile update"
      )
    end

    def update_and_provision_contact(company_profile, contact, attributes, updated_by)
      contact.assign_attributes(attributes)
      yield save_contact(contact, updated_by, action: "company_profile_contact_update")
      provision_contact_user(company_profile, contact, updated_by)
    end

    def create_contact(company_profile, designation, attributes, updated_by)
      contact = company_profile.contacts.build(attributes.merge(designation: designation))
      yield save_contact(contact, updated_by, action: "company_profile_contact_create")
      provision_contact_user(company_profile, contact, updated_by)
    end

    def save_contact(contact, updated_by, action:)
      with_audited_user(updated_by) do
        contact.audit_comment = audit_comment(action, "Company profile update")
        contact.save ? Success(contact) : Failure(contact)
      end
    end

    def provision_contact_user(company_profile, contact, updated_by)
      Fisherman::ProvisionUser.call(
        company_profile: company_profile,
        provisioning_source: Fisherman::ProvisionUser::DOFI_COMPANY_PROFILE,
        created_by: updated_by,
        name: contact.full_name,
        ic_number: contact.ic_no,
        company_profile_contact: contact
      )
    end
  end
end
