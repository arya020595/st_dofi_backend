require "test_helper"

# Who signed in and out, and when: docs/operations/user-activity-audit.md.
class UserActivityAuditTest < ActionDispatch::IntegrationTest
  setup { @officer = create(:user) }

  test "sign-in and sign-out each write one audit row; other requests write none" do
    headers = auth_headers_for(@officer, password: nil)
    get "/api/v1/auth/me", headers: headers
    delete "/api/v1/auth/sign_out", headers: headers

    assert_response :ok
    assert_equal [["login", @officer.id, "127.0.0.1"], ["logout", @officer.id, "127.0.0.1"]], activity(@officer)
  end

  test "a refused sign-in or sign-out writes nothing" do
    post "/api/v1/auth/sign_in", params: { user: { username: @officer.username, password: "wrong" } }, as: :json
    delete "/api/v1/auth/sign_out"

    assert_response :unauthorized
    assert_empty activity(@officer)
  end

  test "a BruneiID sign-in is recorded only when it issues a token" do
    active = create(:user, :fins_governed_fisherman)
    suspended = create(:user, :fins_governed_fisherman, fisherman_status: "suspended")

    with_brunei_id_mock do
      [active, suspended].each do |user|
        post "/api/v1/auth/brunei_id", params: { ic_number: user.ic_number, audience: "fisherman" }, as: :json
      end
    end

    assert_equal [["login", active.id, "127.0.0.1"]], activity(active)
    assert_empty activity(suspended)
  end

  private

  def activity(user)
    user.audits.where(action: %w[login logout]).reorder(:version).pluck(:action, :user_id, :remote_address)
  end

  def with_brunei_id_mock
    original = Rails.configuration.x.brunei_id_mock_enabled
    Rails.configuration.x.brunei_id_mock_enabled = true
    Rails.application.reload_routes!
    yield
  ensure
    Rails.configuration.x.brunei_id_mock_enabled = original
    Rails.application.reload_routes!
  end
end
