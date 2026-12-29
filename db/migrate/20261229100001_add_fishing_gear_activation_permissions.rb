# Lets a DoFi Officer switch a company's fishing gear off and on. Deploys only run db:prepare (no re-seed), so this
# creates the two permission rows and grants them to the seeded DoFi Officer role, which holds every catalog code
# (db/seeds/roles.rb). Other officer roles get them from the Role editor. The metadata is a frozen copy of what the
# catalog computes today, so a later catalog edit cannot change what this migration does on a fresh database.
class AddFishingGearActivationPermissions < ActiveRecord::Migration[8.1]
  class MigrationPermission < ActiveRecord::Base
    self.table_name = "permissions"
  end

  class MigrationRole < ActiveRecord::Base
    self.table_name = "roles"
  end

  class MigrationPermissionRole < ActiveRecord::Base
    self.table_name = "permission_roles"
  end

  NAMES = {
    "companies_vessel_approvals.deactivate" => "Deactivate Fishing Gear",
    "companies_vessel_approvals.reactivate" => "Reactivate Fishing Gear"
  }.freeze
  METADATA = {
    resource: "companies_vessel_approvals", platform_scope: "dofi_officer",
    section: "profiling", section_order: 3, resource_order: 2
  }.freeze

  def up
    role_ids = MigrationRole.where(kind: "DoFi Officer").pluck(:id)

    NAMES.each do |code, name|
      permission = MigrationPermission.find_or_initialize_by(code: code)
      permission.update!(name: name, **METADATA)
      role_ids.each do |role_id|
        MigrationPermissionRole.find_or_create_by!(role_id: role_id, permission_id: permission.id)
      end
    end
  end

  def down
    permission_ids = MigrationPermission.where(code: NAMES.keys).pluck(:id)
    MigrationPermissionRole.where(permission_id: permission_ids).delete_all
    MigrationPermission.where(id: permission_ids).delete_all
  end
end
