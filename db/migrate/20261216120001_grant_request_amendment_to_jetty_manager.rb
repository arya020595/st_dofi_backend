# db/seeds/roles.rb gave the Jetty Manager role `manifest_approvals.amendment`, a code that had been renamed to
# `manifest_approvals.request_amendment`. It matched no row, so the role was silently seeded without the right to send
# a Port-Out or Port-In back for amendment. The seed is fixed, but deploys don't re-seed: this grants it on existing
# databases. A fresh database has no roles yet here and gets the grant from the seed.
class GrantRequestAmendmentToJettyManager < ActiveRecord::Migration[8.1]
  class MigrationPermission < ActiveRecord::Base
    self.table_name = "permissions"
  end

  class MigrationRole < ActiveRecord::Base
    self.table_name = "roles"
  end

  class MigrationPermissionRole < ActiveRecord::Base
    self.table_name = "permission_roles"
  end

  METADATA = {
    name: "Amendment Port In/Port Out", resource: "manifest_approvals", platform_scope: "dofi_officer",
    section: "manifest", section_order: 2, resource_order: 2
  }.freeze

  def up
    role = MigrationRole.find_by(kind: "Jetty Manager")
    return unless role

    permission = MigrationPermission.find_or_initialize_by(code: "manifest_approvals.request_amendment")
    permission.update!(METADATA) if permission.new_record?
    MigrationPermissionRole.find_or_create_by!(role_id: role.id, permission_id: permission.id)
  end

  # Nothing to undo: whether the role already held the grant before `up` is not recorded.
  def down; end
end
