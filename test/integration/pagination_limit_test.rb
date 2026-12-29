require "test_helper"

# config/initializers/pagy.rb: a client may choose its page size, up to 100 rows.
class PaginationLimitTest < ActionDispatch::IntegrationTest
  test "the limit param is honoured up to the maximum" do
    role = create(:role, kind: Role::DOFI_OFFICER, permissions: [create(:permission, code: "ports.list")])
    officer = create(:user, :officer_shaped, role: role, password: "Password123!",
                                             password_confirmation: "Password123!")
    headers = auth_headers_for(officer, password: "Password123!")

    limits = [nil, 50, 1000].map do |limit|
      get "/api/v1/admin/master_data/ports", params: { limit: limit }.compact, headers: headers
      response.parsed_body.dig("meta", "limit")
    end

    assert_equal [25, 50, 100], limits
  end
end
