module Api
  module V1
    class NotificationsController < ApplicationController
      include RansackSearchable

      before_action :set_notification, only: :read

      def index
        notifications = apply_ransack_search(current_user.notifications.recent_first, default_sort: "created_at desc")
        pagy, records = pagy(:offset, notifications)
        render json: {
          status: "success",
          data: NotificationBlueprint.render_as_hash(records),
          meta: pagination_meta(pagy).merge(unread_count: current_user.notifications.unread.count)
        }
      end

      def read
        unread_count = Notifications::MarkRead.call(notification: @notification)
        render json: {
          status: "success",
          data: NotificationBlueprint.render_as_hash(@notification),
          meta: { unread_count: }
        }
      end

      def read_all
        unread_count = Notifications::MarkAllRead.call(user: current_user)
        render json: { status: "success", meta: { unread_count: } }
      end

      private

      def set_notification
        @notification = current_user.notifications.find(params.expect(:id))
      end
    end
  end
end
