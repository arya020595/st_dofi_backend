# Search, Filter, Sort & Pagination — Frontend Contract

This is the contract for `index` (list) endpoints that support searching, filtering, sorting, and
pagination. It currently covers:

| Endpoint | Paginated? | Auth required | Permission needed |
|---|---|---|---|
| `GET /api/v1/admin/users` | Yes | Yes (JWT) | `users.list` |
| `GET /api/v1/admin/roles` | Yes | Yes (JWT) | `roles.list` |
| `GET /api/v1/permissions` | No (returns full filtered list) | Yes (JWT) | any authenticated user |
| `GET /api/v1/admin/master_data/ports` (also `/api/v1/fisherman/master_data/ports`, read-only) | Yes | Yes (JWT) | `ports.list` |
| `GET /api/v1/admin/master_data/zones` (also `/api/v1/fisherman/master_data/zones`, read-only) | Yes | Yes (JWT) | `zones.list` |
| `GET /api/v1/admin/master_data/fishing_gears` (also `/api/v1/fisherman/master_data/fishing_gears`, read-only) | Yes | Yes (JWT) | `fishing_gears.list` |
| `GET /api/v1/admin/master_data/nationalities` | Yes | Yes (JWT) | `nationalities.list` |
| `GET /api/v1/admin/master_data/positions` | Yes | Yes (JWT) | `positions.list` |
| `GET /api/v1/admin/master_data/reasons` | Yes | Yes (JWT) | `manifest_skip_reasons.list` |
| `GET /api/v1/admin/external_users/jetty_managers` | Yes | Yes (JWT) | `external_users.list` |
| `GET /api/v1/admin/external_users/fishermen` | Yes | Yes (JWT) | `external_users.list` |
| `GET /api/v1/admin/rocbn/companies` (external ROCBN registry, read-only) | Yes | Yes (JWT) | `rocbn_companies.list` |

Send the JWT the same way as every other endpoint: `Authorization: Bearer <token>`.

---

## Request shape

All search/filter/sort params are nested under a single `q` object. Pagination params
(`page`, `limit`) are top-level, sibling to `q`.

```
GET /api/v1/admin/users?q[name_cont]=alice&q[status_eq]=active&q[s]=created_at desc&page=2&limit=25
```

As a query string (URL-encoded):

```
/api/v1/admin/users?q%5Bname_cont%5D=alice&q%5Bstatus_eq%5D=active&q%5Bs%5D=created_at+desc&page=2&limit=25
```

---

## Response shape

```json
{
  "status": "success",
  "data": [
    { "id": "5f1c...", "name": "Alice Tan", "email": "alice@example.com", "...": "..." }
  ],
  "meta": { "page": 2, "pages": 5, "count": 113, "limit": 25 }
}
```

- `meta` is only present on **paginated** endpoints (Users, Roles). `Permissions` has no `meta` key —
  it's small reference data and is always returned in full (filtered, not paginated).
- `data` is always an array, shaped per the resource's blueprint (`UserBlueprint`, `RoleBlueprint`,
  `PermissionBlueprint`).

---

## Pagination

| Param | Type | Default | Max | Notes |
|---|---|---|---|---|
| `page` | integer | `1` | — | 1-indexed |
| `limit` | integer | `25` | `100` | Values above 100 are silently clamped to 100 |

`meta` fields: `page` (current page), `pages` (total pages), `count` (total matching records, after
filtering), `limit` (effective page size).

---

## Sorting — `q[s]`

Format: `"<field> <direction>"`, direction is `asc` or `desc`.

```
# single sort
?q[s]=name asc

# multi-sort (array form) — sorts are applied in the order given
?q[s][]=role_id asc&q[s][]=created_at desc
```

If `q[s]` is omitted, the server falls back to a default sort per resource:

| Resource | Default sort |
|---|---|
| Users | `created_at desc` |
| Roles | `name asc` |
| Permissions | `code asc` |

---

## Filtering — `q[<field>_<predicate>]=<value>`

Combine any number of filters; they're AND-ed together by default.

| Predicate | Meaning | Example |
|---|---|---|
| `_eq` | equals | `q[status_eq]=active` |
| `_not_eq` | not equals | `q[status_not_eq]=inactive` |
| `_cont` | contains (case-insensitive) | `q[name_cont]=tan` |
| `_not_cont` | does not contain | `q[name_not_cont]=test` |
| `_start` | starts with | `q[email_start]=alice` |
| `_end` | ends with | `q[email_end]=@example.com` |
| `_gt` / `_gteq` | greater than / or equal | `q[created_at_gteq]=2026-01-01` |
| `_lt` / `_lteq` | less than / or equal | `q[created_at_lteq]=2026-06-01` |
| `_in` / `_not_in` | in / not in a list | `q[role_id_in][]=<uuid1>&q[role_id_in][]=<uuid2>` |
| `_null` / `_not_null` | is null / is not null | `q[discarded_at_null]=1` |
| `_present` / `_blank` | not null / null (alias of above) | `q[discarded_at_blank]=1` |

OR-ing two whitelisted fields is also available via the `_or_` combinator, e.g.:

```
q[name_or_email_cont]=alice
```

**Unknown or non-whitelisted fields are silently ignored** (not an error) — e.g. `q[encrypted_password_cont]=x`
has no effect and the request still returns `200 OK`. Only the fields listed below can be filtered or sorted.

---

## Per-resource reference

### Users — `GET /api/v1/admin/users`

Filterable/sortable fields (`ransackable_attributes` on `User`):

`id`, `name`, `email`, `employee_id`, `status`, `preferred_locale`, `unit`, `position`, `role_id`,
`doft_registration_no`, `ic_number`, `registration_type`, `username_directory`, `discarded_at`,
`created_at`, `updated_at`

Notes:
- `id` and `role_id` are UUID strings — use `_eq`/`_in`, not `_cont`.
- `preferred_locale` is one of `en`, `ms`.
- Sensitive Devise columns (`encrypted_password`, `jti`, `reset_password_token`, etc.) are **not**
  whitelisted and can never be filtered/sorted on.
- Associations (e.g. filtering by `role.name`) are not enabled yet — only `role_id` (exact match) is
  available today.

Example — active users whose name or email contains "tan", sorted by name:

```
GET /api/v1/admin/users?q[status_eq]=active&q[name_or_email_cont]=tan&q[s]=name asc
```

### Roles — `GET /api/v1/admin/roles`

Filterable/sortable fields (`ransackable_attributes` on `Role`):

`id`, `kind`, `name`, `description`, `created_at`, `updated_at`

Example — roles created in the last 30 days:

```
GET /api/v1/admin/roles?q[created_at_gteq]=2026-05-20&q[s]=created_at desc
```

### Permissions — `GET /api/v1/permissions`

Filterable/sortable fields (`ransackable_attributes` on `Permission`):

`id`, `code`, `name`, `platform_scope`, `created_at`, `updated_at`

This endpoint is **not paginated** — `page`/`limit` are ignored, `data` always contains every
permission matching the filter. Default sort is `code asc`, which is not the Role editor's display
order; see [`docs/rbac/permission-catalog.md`](../rbac/permission-catalog.md) §4 for grouping and
ordering the list.

Example — permissions whose code contains "export":

```
GET /api/v1/permissions?q[code_cont]=export
```

### Ports — `GET /api/v1/admin/master_data/ports` (also `/api/v1/fisherman/master_data/ports`, read-only)

Filterable/sortable fields: `id`, `port_name`, `latitude`, `longitude`, `created_at`, `updated_at`

Default sort: `created_at desc`

### Zones — `GET /api/v1/admin/master_data/zones` (also `/api/v1/fisherman/master_data/zones`, read-only)

Filterable/sortable fields: `id`, `name`, `zone_type`, `start_range`, `end_range`, `created_at`, `updated_at`

Default sort: `name asc`

### Fishing Gears — `GET /api/v1/admin/master_data/fishing_gears` (also `/api/v1/fisherman/master_data/fishing_gears`, read-only)

Filterable/sortable fields: `id`, `local_name`, `name`, `gear_type`, `unit`, `size`, `fee`, `created_at`, `updated_at`

Default sort: `created_at desc`

### Nationalities — `GET /api/v1/admin/master_data/nationalities`

Filterable/sortable fields: `id`, `name`, `code`, `created_at`, `updated_at`

Default sort: `created_at desc`

### Positions — `GET /api/v1/admin/master_data/positions`

Filterable/sortable fields: `id`, `name`, `category`, `created_at`, `updated_at`

Default sort: `created_at desc`

Valid `category` values: `Fisherman`, `Jetty Manager`, `DoFi Officer`

### Reasons — `GET /api/v1/admin/master_data/reasons`

Filterable/sortable fields: `id`, `name`, `discarded_at`, `created_at`, `updated_at`

Default sort: `created_at desc`

Soft-deleted via Discard — `DELETE` sets `discarded_at` rather than removing the record.

### External Users — `GET /api/v1/admin/external_users/jetty_managers` and `/fishermen`

One endpoint per tab of User Management → External Users; the tab itself is fixed by the endpoint, not
a filter. Every filter is a plain column predicate on `User` (no computed fields), and each tab filters
on its own lifecycle column — the same value its rows show in the response `status` field.

| Screen control | Jetty Manager tab | Fisherman tab |
|---|---|---|
| Search Full Name | `q[name_cont]` | `q[name_cont]` |
| Search IC No. | `q[ic_number_or_normalized_ic_number_cont]` | same |
| Select Unit | `q[unit_eq]` | n/a (fishermen have no unit) |
| Select Position | `q[position_eq]` | n/a (fishermen have no position) |
| Select Status | `q[status_eq]` — `active` / `inactive` | `q[fisherman_status_eq]` — `active` / `suspended` |
| Column sort | `q[s]=name\|ic_number\|unit\|position\|status asc\|desc` | `q[s]=name\|ic_number\|fisherman_status asc\|desc` |
| Reset | drop `q` | drop `q` |

- **IC search** works whether the officer types the dash or not: `01-109878` matches `ic_number`,
  `01109878` matches `normalized_ic_number`. Trim spaces before sending.
- **Only Active/Not Active rows**: the Fisherman tab also lists `claimable` (provisioned by Company
  Profiling, not yet claimed via BruneiID) and `revoked` (replaced contact) accounts — send
  `q[fisherman_status_in][]=active&q[fisherman_status_in][]=suspended`.

Default sort: `created_at desc`

Example: active or inactive Jetty Managers in the Docks unit, sorted by name:

```
GET /api/v1/admin/external_users/jetty_managers?q[status_in][]=active&q[status_in][]=inactive&q[unit_eq]=Docks&q[s]=name asc
```

Example: suspended ("Not Active") fishermen:

```
GET /api/v1/admin/external_users/fishermen?q[fisherman_status_eq]=suspended
```

### Company Profiles — `GET /api/v1/admin/company_profiles`

Backs both Profiling sub-modules. Filterable/sortable fields: `id`, `profile_number`, `dofi_registration_no`,
`registration_type`, `company_name`, `rocbn_no`, `approval_status`, `discarded_at`, `created_at`, `updated_at`.

Each row carries two status fields; they never disagree. `profiling_status` is display-only (not filterable):

| `approval_status` | `profiling_status` (Status column) | Meaning | Sub-module |
|---|---|---|---|
| `pending` | `incomplete` | A required tab (Boat, Fishing Gear, Fisherman/Crew, Uploaded Documents) has no record yet | Profiling Approval |
| `pending` | `required_approval` | Every tab has at least one record, but not every item is approved | Profiling Approval |
| `approved` | `approved` | Every tab is filled and every item approved | Approved Profiling |

- **Splitting the sub-modules**: `q[approval_status_eq]=pending` (Profiling Approval) and
  `q[approval_status_eq]=approved` (Approved Profiling).
- A tab counts once it has one kept record; a gear counts only while its vessel is kept. Removing the last record
  of a tab from an approved, complete profile sends it back to `pending`.
- Profiles approved before this rule (2026-12-14) while a tab was still empty stay `approved` (Status `approved`), so
  their fisherman keeps Request Port-Out, which the fisherman app locks while the profile is `pending`. Their next
  add/edit puts them back to `pending` as usual, and from then on they need every tab filled to be approved again.

Default sort: `created_at desc`

```
GET /api/v1/admin/company_profiles?q[approval_status_eq]=pending&q[s]=updated_at desc
```

### ROCBN companies — `GET /api/v1/admin/rocbn/companies`

The Add Profiling company lookup, backed by an external registry (a separate MySQL table), not by our PostgreSQL.
It is a *search*, not a browsable list: **at least one criterion is required**, otherwise the answer is `422`
(blank values, unknown fields and filters that match everything, such as `company_name_present`, do not count).

| Screen control | Param |
|---|---|
| Search Company Name | `q[company_name_cont]` — part of the name, case-insensitive, whitespace squished, `%`/`_` literal |
| Search ROCBN No. | `q[rocbn_number_eq]` — exact, case-insensitive |

Filterable fields: `company_name`, `rocbn_number` only. Both together narrow the result. Sorting is fixed (`name`,
then `id`); `q[s]` is ignored. Rows soft-deleted in the registry never appear. Each row is
`{ id, rocbn_number, company_name, company_address }`; `GET .../rocbn/companies/:id` returns the detail used to
autofill the form. Contract, field mapping and setup: [`../rocbn/company-lookup.md`](../rocbn/company-lookup.md).

```
GET /api/v1/admin/rocbn/companies?q[company_name_cont]=Amiirul
GET /api/v1/admin/rocbn/companies?q[rocbn_number_eq]=RC90000001
```

---

## Frontend usage example

```js
async function fetchUsers({ name, status, page = 1, limit = 25, sort = "created_at desc" } = {}) {
  const params = new URLSearchParams();
  if (name) params.set("q[name_cont]", name);
  if (status) params.set("q[status_eq]", status);
  params.set("q[s]", sort);
  params.set("page", page);
  params.set("limit", limit);

  const res = await fetch(`/api/v1/admin/users?${params}`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  const { status: result, data, meta } = await res.json();
  return { users: data, pagination: meta };
}
```

For multi-sort, append the same key multiple times with the `[]` suffix
(`URLSearchParams` supports repeated keys natively):

```js
const params = new URLSearchParams();
params.append("q[s][]", "role_id asc");
params.append("q[s][]", "created_at desc");
```

---

## Adding a new searchable resource (backend note)

To extend this contract to a new `index` action:

1. Include `RansackSearchable` in the controller (`app/controllers/concerns/ransack_searchable.rb`).
2. Call `apply_ransack_search(policy_scope(Model), default_sort: "...")` and pass the result into `pagy`.
3. Define `ransackable_attributes` (and `ransackable_associations`, even if `[]`) on the model — Ransack
   raises an error if `ransackable_associations` isn't defined at all, even for attribute-only queries.

If a plain column predicate isn't enough, it's still not more controller code — see
[`docs/architecture/thin-controllers-and-query-objects.md`](../architecture/thin-controllers-and-query-objects.md) §4:
a public value that needs translating is a `ransacker` on the model; which rows an endpoint may show at
all is a policy Scope; an extra business condition on top of that is a Query object.
