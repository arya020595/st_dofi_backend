module Notifications
  # Marks one notification as read (idempotent), then syncs the badge on the user's other tabs/devices.
  # Returns the remaining unread count.
  class MarkRead
    def self.call(...) = new.call(...)

    def initialize(count_broadcaster: BroadcastUnreadCount)
      @count_broadcaster = count_broadcaster
    end

    def call(notification:)
      notification.mark_read!
      count_broadcaster.call(user: notification.user)
    end

    private

    attr_reader :count_broadcaster
  end
end
