module Notifications
  # Pushes the user's current unread count to every open tab/device (NotificationsChannel) after a read. Unlike
  # CreateAndBroadcast's "notification_summary" it carries no `info`: it only syncs the badge.
  class BroadcastUnreadCount
    def self.call(...) = new.call(...)

    def initialize(broadcaster: NotificationsChannel, error_reporter: Rails.error)
      @broadcaster = broadcaster
      @error_reporter = error_reporter
    end

    # Returns the unread count, whether or not the broadcast succeeded (a failed push must not fail the request).
    def call(user:)
      count = user.notifications.unread.count
      broadcast(user, count)
      count
    end

    private

    attr_reader :broadcaster, :error_reporter

    def broadcast(user, count)
      broadcaster.broadcast_to(user, { type: "notification_read", count: })
    rescue StandardError => e
      error_reporter.report(e, handled: true, context: { user_id: user.id })
    end
  end
end
