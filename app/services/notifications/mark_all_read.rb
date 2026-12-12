module Notifications
  # Marks every unread notification of the user as read (already-read rows keep their original read_at), then
  # syncs the badge on the user's other tabs/devices. Returns the remaining unread count (0).
  class MarkAllRead
    def self.call(...) = new.call(...)

    def initialize(count_broadcaster: BroadcastUnreadCount)
      @count_broadcaster = count_broadcaster
    end

    def call(user:)
      now = Time.current
      user.notifications.unread.update_all(read_at: now, updated_at: now) # rubocop:disable Rails/SkipsModelValidations
      count_broadcaster.call(user:)
    end

    private

    attr_reader :count_broadcaster
  end
end
