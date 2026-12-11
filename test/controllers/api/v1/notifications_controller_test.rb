require "test_helper"

module Api
  module V1
    class NotificationsControllerTest < ActionDispatch::IntegrationTest
      include ActionCable::TestHelper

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

      # These assertions cover a single stateful read/read-again workflow.
      test "read_all marks all pages, isolates users and remains idempotent" do # rubocop:disable Minitest/MultipleAssertions
        notifications = create_list(:notification, 25, user: @user)
        previously_read = create(:notification, user: @user, read_at: 1.day.ago)
        original_read_at = previously_read.read_at
        other = create(:notification)

        get "/api/v1/notifications", params: { limit: 10 }, headers: @headers

        assert_equal 10, response.parsed_body.fetch("data").size

        patch "/api/v1/notifications/read_all", headers: @headers

        assert_response :ok
        assert_equal({ "status" => "success", "meta" => { "unread_count" => 0 } }, response.parsed_body)
        assert(notifications.all? { |notification| notification.reload.read_at? })
        assert_equal original_read_at, previously_read.reload.read_at
        assert_nil other.reload.read_at

        timestamps = notifications.map(&:read_at)
        patch "/api/v1/notifications/read_all", headers: @headers

        assert_response :ok
        assert_equal 0, response.parsed_body.dig("meta", "unread_count")
        reloaded_timestamps = notifications.map { |notification| notification.reload.read_at }

        assert_equal timestamps, reloaded_timestamps
        assert_equal original_read_at, previously_read.reload.read_at
      end

      test "read_all works for a fisherman" do
        fisherman = create(:user, :fins_governed_fisherman, fisherman_status: "active", claimed_at: Time.current,
                                                            brunei_id_verified_at: Time.current)
        headers = auth_headers_for(fisherman, password: @password)
        notification = create(:notification, user: fisherman)

        patch "/api/v1/notifications/read_all", headers: headers

        assert_response :ok
        assert_predicate notification.reload, :read_at?
        assert_equal 0, response.parsed_body.dig("meta", "unread_count")
      end

      # rubocop:disable Minitest/MultipleAssertions -- the response and broadcast describe the same arrival
      test "notifications created after the update remain unread and are counted and broadcast" do
        previous = create(:notification, user: @user)
        new_notification = nil
        inserted = false
        subscriber = lambda do |*args|
          payload = args.last
          next if inserted || !payload[:sql].match?(/\AUPDATE "notifications"/i)

          inserted = true
          new_notification = Notifications::CreateAndBroadcast.call(
            user: @user, attributes: { notification_type: "new", title: "New", message: "New notification" }
          )
        end

        messages = capture_broadcasts(NotificationsChannel.broadcasting_for(@user)) do
          ActiveSupport::Notifications.subscribed(subscriber, "sql.active_record") do
            patch "/api/v1/notifications/read_all", headers: @headers
          end
        end

        assert_response :ok
        assert_predicate previous.reload, :read_at?
        assert_not_nil new_notification
        assert_nil new_notification.reload.read_at
        assert_equal 1, response.parsed_body.dig("meta", "unread_count")
        assert_equal 1, messages.sole.fetch("count")
        assert_equal new_notification.id, messages.sole.fetch("info").fetch("id")
      end
      # rubocop:enable Minitest/MultipleAssertions

      test "read_all requires authentication" do
        patch "/api/v1/notifications/read_all"

        assert_response :unauthorized
      end
    end
  end
end
