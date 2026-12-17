module Notifications
  # Officer-platform users to notify: the active ones whose role holds the given `<resource>.notify` permission.
  # That checkbox in the Role editor is the only rule; being allowed to approve or verify does not matter here.
  class OfficerRecipients
    def self.call(permission_code)
      User.kept
          .joins(role: :permissions)
          .where(status: "active", roles: { platform_scope: Role::DOFI_OFFICER_PLATFORM })
          .where(permissions: { code: permission_code })
          .distinct
    end
  end
end
