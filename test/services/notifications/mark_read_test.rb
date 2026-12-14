require "test_helper"

class Notifications::MarkReadTest < ActiveSupport::TestCase
  include ActionCable::TestHelper

  test "MarkRead marks one notification and broadcasts the remaining unread count" do
    user = create(:user)
    notification = create(:notification, user:)
    create(:notification, user:)

    messages = capture_broadcasts(NotificationsChannel.broadcasting_for(user)) do
      @count = Notifications::MarkRead.call(notification:)
    end

    assert_predicate notification.reload, :read_at?
    assert_equal 1, @count
    assert_equal [{ "type" => "notification_read", "count" => 1 }], messages
  end

  test "MarkAllRead marks every unread notification and broadcasts a count of 0" do
    user = create(:user)
    notifications = create_list(:notification, 3, user:)
    other_users = create(:notification)

    messages = capture_broadcasts(NotificationsChannel.broadcasting_for(user)) do
      @count = Notifications::MarkAllRead.call(user:)
    end

    assert_equal [true, false, 0, [{ "type" => "notification_read", "count" => 0 }]],
                 [notifications.all? { |n| n.reload.read_at? }, other_users.reload.read_at?, @count, messages]
  end

  test "a failed broadcast is reported but still returns the count and keeps the read state" do
    user = create(:user)
    notification = create(:notification, user:)
    broadcaster = Object.new
    broadcaster.define_singleton_method(:broadcast_to) { |*| raise IOError, "broadcast unavailable" }
    reports = []
    reporter = Object.new
    reporter.define_singleton_method(:report) { |error, **options| reports << [error, options] }

    count = Notifications::MarkRead.new(
      count_broadcaster: Notifications::BroadcastUnreadCount.new(broadcaster:, error_reporter: reporter)
    ).call(notification:)

    assert_equal [0, true, IOError, { handled: true, context: { user_id: user.id } }],
                 [count, notification.reload.read_at?, reports.first.first.class, reports.first.last]
  end
end
