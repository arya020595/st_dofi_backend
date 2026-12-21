# Notifications — Frontend Contract

In-app notification inbox for the signed-in user. The routes are shared by officers and fishermen (not under
`admin/` or `fisherman/`) and are always scoped to `current_user.notifications`, so a user can never see or
mark another user's notifications. There is no Pundit permission for reading them.

## Who receives what

Reading the inbox needs no permission, but **who is sent** a review notification is set per role, with the `Notify`
checkbox in User Management > Roles. Ticked means every active user with that role is notified; unticked means none
of them is. Nothing else is checked: the right to approve or verify does not subscribe a role, and no role is treated
specially in code ([`OfficerRecipients`](../../app/services/notifications/officer_recipients.rb)).

| Permission | `notification_type` | Sent when |
|---|---|---|
| `manifest_approvals.notify` | `manifest.port_out_review_required`, `manifest.port_out_resubmitted`, `manifest.port_in_review_required`, `manifest.port_in_resubmitted` | a Port-Out / Port-In needs approval |
| `capture_report_verifications.notify` | `manifest.capture_report_review_required`, `manifest.capture_report_resubmitted` | a Capture Report needs verification |
| `companies_vessel_approvals.notify` | `profiling.vessel_review_required`, `profiling.fishing_gear_review_required` | a fisherman adds a vessel / fishing gear, or edits a reviewed one |
| `companies_crew_approvals.notify` | `profiling.crew_review_required` | same, for crew |
| `companies_document_approvals.notify` | `profiling.document_review_required` | same, for documents |

The built-in DoFi Officer role (the admins) holds all five. The built-in Jetty Manager role holds
`manifest_approvals.notify`. A custom role receives only what is ticked.

For the `profiling.*_review_required` types:

- An edit notifies only when it sends an approved or amendment-required record back to pending. Further edits while it
  is still pending don't notify again, and records an officer adds or edits never do.
- `resource_type` / `resource_id` identify the record (`CompaniesVessel`, `CompaniesFishingGear`, `CompaniesCrew`,
  `CompaniesDocument`). Use `metadata.company_profile_id` to open the company's approval page.

Decisions (approved, verified, amendment required) go to the fisherman side and have no checkbox: the company's Owner
and Admin, plus the manifest's creator for manifest decisions.

## List + unread counter

```
GET /api/v1/notifications
Authorization: Bearer <jwt>
```

Newest first, paginated, Ransack-searchable (e.g. `q[read_at_null]=true` for unread only; see
[search-filter-sort-pagination.md](search-filter-sort-pagination.md)).

```json
{
  "status": "success",
  "data": [ { "id": "…", "notification_type": "…", "title": "…", "message": "…", "read_at": null, "…": "…" } ],
  "meta": { "page": 1, "pages": 1, "count": 12, "limit": 20, "unread_count": 5 }
}
```

`meta.unread_count` is the user's **total** unread count, independent of page and filter. This is the badge
counter. (`meta.count` is the filtered total, not the unread count.)

## Mark one as read

```
PATCH /api/v1/notifications/:id/read
```

Sets `read_at` on that notification only (idempotent) and returns it plus the remaining
`meta.unread_count` (previous count − 1 if it was unread). `404` for another user's notification.

## Mark all as read — the counter reset

```
PATCH /api/v1/notifications/read_all
```

Sets `read_at` on every unread notification of the current user; already-read rows keep their original
`read_at`. Idempotent.

```json
{ "status": "success", "meta": { "unread_count": 0 } }
```

**Product rule:** clicking any notification resets the counter to 0. The frontend calls `read_all` on that click
(it also covers the clicked notification, so a separate `…/:id/read` call is not needed) and renders
`meta.unread_count`. Because it is persisted, the counter stays 0 after a reload.

## Realtime badge sync

`NotificationsChannel` (stream for the current user) pushes two message types; both carry the user's total
unread `count`:

| `type` | Sent when | Payload |
|---|---|---|
| `notification_summary` | a new notification is created | `{ type, count, info: <notification> }` |
| `notification_read` | `…/:id/read` or `read_all` succeeds | `{ type, count }` |

On `notification_read`, set the badge to `count` — this keeps other open tabs/devices in sync when the user reads
notifications in one of them. The HTTP response still returns `meta.unread_count`, so the acting tab does not
need the broadcast. A failed broadcast is reported to the error tracker but never fails the request.
