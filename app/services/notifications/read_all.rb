module Notifications
  class ReadAll
    def self.call(user:)
      now = Time.current
      # A single SQL update marks only rows still unread, including under concurrent requests.
      user.notifications.unread.update_all(read_at: now, updated_at: now) # rubocop:disable Rails/SkipsModelValidations
      user.notifications.unread.count
    end
  end
end
