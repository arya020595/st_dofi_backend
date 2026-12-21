# Who is notified in the officer dashboard is now its own permission, `<resource>.notify`, instead of following the
# right to approve or verify. Deploys only run db:prepare (no re-seed), so this migration creates the five rows and
# grants each one to the officer-platform roles that could already act on that resource, plus the seeded DoFi Officer
# role, which holds every catalog code (db/seeds/roles.rb). Nobody stops being notified on deploy; an admin then
# unticks Notify per role. The metadata below is a frozen copy of what the catalog computes today, so a later catalog
# edit cannot change what this migration does on a fresh database.
class AddNotifyPermissions < ActiveRecord::Migration[8.1]
  class MigrationPermission < ActiveRecord::Base
    self.table_name = "permissions"
  end

  class MigrationRole < ActiveRecord::Base
    self.table_name = "roles"
  end

  class MigrationPermissionRole < ActiveRecord::Base
    self.table_name = "permission_roles"
  end

  # granted_with: the existing code whose holders were, or would have been, the recipients.
  NOTIFY_PERMISSIONS = [
    { resource: "manifest_approvals", section: "manifest", section_order: 2, resource_order: 2,
      granted_with: "manifest_approvals.approve" },
    { resource: "capture_report_verifications", section: "manifest", section_order: 2, resource_order: 4,
      granted_with: "capture_report_verifications.verify" },
    { resource: "companies_vessel_approvals", section: "profiling", section_order: 3, resource_order: 2,
      granted_with: "companies_vessel_approvals.approve" },
    { resource: "companies_crew_approvals", section: "profiling", section_order: 3, resource_order: 3,
      granted_with: "companies_crew_approvals.approve" },
    { resource: "companies_document_approvals", section: "profiling", section_order: 3, resource_order: 4,
      granted_with: "companies_document_approvals.approve" }
  ].freeze

  def up
    NOTIFY_PERMISSIONS.each do |definition|
      grant(upsert_permission(definition), recipient_role_ids(definition.fetch(:granted_with)))
    end
  end

  def down
    permission_ids = MigrationPermission.where(code: NOTIFY_PERMISSIONS.map { |row| code_for(row) }).pluck(:id)
    MigrationPermissionRole.where(permission_id: permission_ids).delete_all
    MigrationPermission.where(id: permission_ids).delete_all
  end

  private

  def upsert_permission(definition)
    permission = MigrationPermission.find_or_initialize_by(code: code_for(definition))
    permission.update!(name: "Notify", platform_scope: "dofi_officer", **definition.except(:granted_with))
    permission
  end

  def grant(permission, role_ids)
    now = Time.current
    rows = role_ids.map do |role_id|
      { role_id: role_id, permission_id: permission.id, created_at: now, updated_at: now }
    end
    return if rows.empty?

    MigrationPermissionRole.insert_all(rows, unique_by: %i[role_id permission_id]) # rubocop:disable Rails/SkipsModelValidations
  end

  # Officer-platform roles only: the catalog keeps these codes away from fisherman roles.
  def recipient_role_ids(granted_with)
    officer_roles = MigrationRole.where(platform_scope: "dofi_officer")
    reviewers = MigrationPermissionRole.where(
      permission_id: MigrationPermission.where(code: granted_with).select(:id)
    ).select(:role_id)

    officer_roles.where(id: reviewers).or(officer_roles.where(kind: "DoFi Officer")).pluck(:id)
  end

  def code_for(definition) = "#{definition.fetch(:resource)}.notify"
end
