# User activity audit

Every sign-in and sign-out adds a row to the `audits` table (the Audited gem), next to the account changes already
recorded there. There is no API or screen for it: read it from the database.

| Activity | `action` |
| --- | --- |
| Sign-in (any user: Active Directory or BruneiID) | `login` |
| Sign-out | `logout` |

`User#record_activity!` writes them.

Every row has the user (`user_id`), the time (`created_at`, UTC), the address (`remote_address`) and the request id
(`request_uuid`).

```sql
SELECT a.created_at, u.name, a.action, a.remote_address
FROM audits a JOIN users u ON u.id = a.user_id
WHERE a.auditable_type = 'User' AND a.action IN ('login', 'logout')
ORDER BY a.created_at DESC
LIMIT 100;
```

Not recorded: refused sign-ins, and sessions that expire (after one day) or are cut off because the account was
deactivated. When a proxy in front of the API does not pass on the client address, `remote_address` is the proxy's.

## Terms & Conditions

A fisherman agrees once, so `users.terms_accepted_at` is the whole record: who agreed and when (`null` means never).
There is no audit row for it. The field is in the user object of the sign-in and `GET /api/v1/auth/me` responses; the
app shows the pop-up while it is `null` and sends the agreement with `PATCH /api/v1/profile/accept_terms` (no
body). The API refuses nothing to those who have not agreed yet, so work recorded offline still syncs.
