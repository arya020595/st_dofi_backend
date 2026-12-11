require "test_helper"

module Api
  module V1
    class NotificationsControllerTest < ActionDispatch::IntegrationTest
      setup do
        @password = "Password123!"
        @user = create(:user, password: @password, password_confirmation: @password)
        @headers = auth_headers_for(@user, password: @password)
      end

      test "index returns only the current user's notification history and unread count" do
        own_notification = create(:notification, user: @user)
        create(:notification)

        get "/api/v1/notifications", headers: @headers

        assert_response :ok
        assert_equal [own_notification.id], response.parsed_body.fetch("data").pluck("id")
        assert_equal 1, response.parsed_body.dig("meta", "unread_count")
      end

      test "read marks only the current user's notification as read" do
        notification = create(:notification, user: @user)

        patch "/api/v1/notifications/#{notification.id}/read", headers: @headers, as: :json

        assert_response :ok
        assert_predicate notification.reload, :read_at?
        assert_equal 0, response.parsed_body.dig("meta", "unread_count")
      end

      test "read leaves the other unread notifications untouched" do
        notification = create(:notification, user: @user)
        other = create(:notification, user: @user)

        patch "/api/v1/notifications/#{notification.id}/read", headers: @headers, as: :json

        assert_response :ok
        assert_not_predicate other.reload, :read_at?
        assert_equal 1, response.parsed_body.dig("meta", "unread_count")
      end

      test "read_all marks every unread notification of the current user as read" do
        notifications = create_list(:notification, 3, user: @user)

        patch "/api/v1/notifications/read_all", headers: @headers, as: :json

        assert_response :ok
        assert(notifications.all? { |n| n.reload.read_at? })
        assert_equal 0, response.parsed_body.dig("meta", "unread_count")
      end

      test "read_all does not touch other users' notifications" do
        create(:notification, user: @user)
        foreign = create(:notification)

        patch "/api/v1/notifications/read_all", headers: @headers, as: :json

        assert_response :ok
        assert_not_predicate foreign.reload, :read_at?
      end

      test "read_all keeps the original read_at of already-read notifications and is idempotent" do
        read_at = 2.days.ago.change(usec: 0)
        already_read = create(:notification, user: @user, read_at: read_at)

        patch "/api/v1/notifications/read_all", headers: @headers, as: :json

        assert_response :ok
        assert_equal read_at, already_read.reload.read_at
        assert_equal 0, response.parsed_body.dig("meta", "unread_count")
      end

      test "read_all requires authentication" do
        patch "/api/v1/notifications/read_all", as: :json

        assert_response :unauthorized
      end
    end
  end
end
