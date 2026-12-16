module Notifications
  # Fishermen told about a decision on their company's records: its active Owner and Admin, plus, when given, the
  # active company user who created the record.
  class FishermanRecipients
    def self.call(company_profile_id:, creator_id: nil)
      User.kept
          .joins(:role)
          .where(status: "active", fisherman_status: "active", company_profile_id:)
          .where(roles: { platform_scope: Role::FISHERMAN_PLATFORM })
          .where("roles.is_default OR roles.is_default_admin OR users.id = ?", creator_id)
    end
  end
end
