# Notifications

Authenticated users access their own inbox at `GET /api/v1/notifications`. The response includes
`meta.unread_count` across the entire inbox, regardless of pagination. `PATCH /api/v1/notifications/:id/read`
marks one owned notification as read.

## Mark all as read

`PATCH /api/v1/notifications/read_all` marks all currently unread notifications belonging to the authenticated
user as read. It needs no request body and is safe to repeat; existing `read_at` values are preserved.

```json
{
  "status": "success",
  "meta": { "unread_count": 0 }
}
```

The count is measured after the update and may be greater than zero if a notification arrives meanwhile.
Notifications created after the update remain unread and continue to use the existing `notification_summary`
WebSocket event. As with any live count, the response reflects a point in time and can change after it is sent.
