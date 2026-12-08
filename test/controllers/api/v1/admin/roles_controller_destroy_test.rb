require "test_helper"

module Api
  module V1
    module Admin
      # A role assigned to an active user cannot be deleted: nullifying it would silently lock that user out
      # (a role-less staff account cannot sign in). See Role#ensure_no_active_users.
      class RolesControllerDestroyTest < ActionDispatch::IntegrationTest
        setup do
          password = "Password123!"
          permissions = %w[list view delete].map do |action|
            Permission.find_or_create_by!(code: "roles.#{action}") do |permission|
              permission.name = "Roles - #{action.capitalize}"
              permission.platform_scope = Permission::DOFI_OFFICER_PLATFORM
            end
          end
          admin_role = create(:role, kind: Role::DOFI_OFFICER, permissions: permissions)
          admin = create(:user, role: admin_role, position: "Administrator", unit: "HQ",
                                password: password, password_confirmation: password)
          @admin_headers = auth_headers_for(admin, password: password)
          @target = create(:role, permissions: [permissions.first])
        end

        test "removes a role no user holds" do
          delete "/api/v1/admin/roles/#{@target.id}", headers: @admin_headers

          assert_response :ok
          assert_not Role.exists?(@target.id)
        end

        test "refuses a role still assigned to an active user" do
          create(:user, role: @target)

          delete "/api/v1/admin/roles/#{@target.id}", headers: @admin_headers

          assert_response :unprocessable_content
          assert_equal ["Role is still assigned to 1 user; reassign them before deleting it"],
                       response.parsed_body["errors"]
        end

        test "a refused delete keeps the role, its permissions and the user's assignment" do
          user_with_role = create(:user, role: @target)
          permission_ids = @target.permission_ids

          delete "/api/v1/admin/roles/#{@target.id}", headers: @admin_headers

          assert_equal @target.id, user_with_role.reload.role_id
          assert_equal permission_ids, @target.reload.permission_ids
        end

        test "ignores soft-deleted users and nullifies their reference" do
          removed_user = create(:user, role: @target)
          removed_user.discard!

          delete "/api/v1/admin/roles/#{@target.id}", headers: @admin_headers

          assert_response :ok
          assert_nil removed_user.reload.role_id
        end
      end
    end
  end
end
