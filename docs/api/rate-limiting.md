# Rate limiting

Rules live in [`config/initializers/rack_attack.rb`](../../config/initializers/rack_attack.rb). Windows are fixed:
the counter starts again at each whole minute (sign-in) or each five minutes (everything else).

## Limits

| Rule | Counted per | Applies to | Limit |
|---|---|---|---|
| `req/account` | account | signed-in requests, except files | 1200 per 5 minutes |
| `attachments/account` | account | signed-in requests to `/api/v1/attachments/` | 1500 per 5 minutes |
| `req/ip` | address | requests without a valid token | 3000 per 5 minutes |
| `logins/username` | username | `POST /api/v1/auth/sign_in` | 10 per minute |
| `logins/ip` | address | `POST /api/v1/auth/sign_in` | 60 per minute |

`GET /up` is never limited.

**Why per account.** Production users reach the system through one network address, so a per-address limit is one
limit shared by all of them. On 2026-12-08 that signed users out. Do not add a tight per-address limit.

**What counts as signed in.** A `Bearer` token that we signed and that has not expired. Anything else is counted by
address.

## What a client gets

```
HTTP/1.1 429 Too Many Requests
retry-after: 42

{"status":"fail","message":"Too many requests. Please try again later."}
```

`retry-after` is the number of seconds until the window that was used up ends. A client should:

- wait that long before trying again, not retry at once;
- keep the user signed in: a `429` says nothing about the session. Only `401` does.

## Changing a limit

Change the number in the initializer, the table above and `test/integration/rate_limit_test.rb`. Throttled requests
are answered before Rails logs them, so look for them in the nginx access log:

```bash
sudo awk '$9==429' /var/log/nginx/access.log | tail
```
