# API Endpoint Structure

A full map of every route in [`config/routes.rb`](../../config/routes.rb) — the source of truth;
this doc mirrors it and should be updated whenever routes.rb changes. For per-resource field
contracts see [`master-data.md`](master-data.md); for list/search/sort/pagination params see
[`search-filter-sort-pagination.md`](search-filter-sort-pagination.md); for locale see
[`locale.md`](locale.md); for the layered request flow (Controller → Policy → Service → Model →
Blueprint) see [`../ARCHITECTURE.md`](../ARCHITECTURE.md) §3.

## Two-layer authorization

Every route under `admin/` or `fisherman/` carries `defaults: { audience: "admin"/"fisherman" }`.
`RequireAudience` (`app/controllers/concerns/require_audience.rb`) is a coarse pre-filter that
rejects a user whose role doesn't belong to that audience before any business logic runs; Pundit
policies (`app/policies`) then do the real per-action/per-record authorization. Both layers run on
every request — audience is not a substitute for Pundit.

```mermaid
graph TB
    ROOT["/api/v1"]
    ROOT --> FLAT["Unnamespaced<br/>profile, auth,<br/>permissions, attachments"]
    ROOT --> ADMIN["admin/<br/>audience: admin<br/>DoFi Officer + Jetty Manager"]
    ROOT --> FISH["fisherman/<br/>audience: fisherman<br/>Fisherman PWA"]

    ADMIN --> A1["users, roles, external_users,<br/>entity_users, dictionaries<br/>(+ groups, families)"]
    ADMIN --> A3["master_data/<br/>ports, zones, fishing_gears,<br/>reasons, nationalities, positions"]
    ADMIN --> A4["approvals/<br/>vessels, crews, fishing_gears,<br/>documents, manifests"]
    ADMIN --> A5["company_profiles/ (+ nested)"]
    ADMIN --> A7["rocbn/companies<br/>(read-only registry lookup)"]
    ADMIN --> A6["manifests/ (only: [])<br/>→ minor_fishermen, expense,<br/>capture_reports (+ nested)"]

    FISH --> F1["manifests<br/>(full CRUD + lifecycle)"]
    FISH --> F2["master_data/<br/>ports, zones, fishing_gears,<br/>reasons, nationalities, positions<br/>(read-only)"]
    FISH --> F3["vessels, captains, crews<br/>(index only)"]
    FISH --> F4["company_profiles/ (+ nested)"]
    FISH --> F5["manifests/ (nested, scope module: manifests)<br/>→ minor_fishermen, expense,<br/>capture_reports (+ nested)"]
```

---

## Unnamespaced (no audience restriction)

Not under `admin/` or `fisherman/` — either symmetric across both audiences with no Pundit
differentiation, or delegates entirely to whichever record owns the resource.

```
GET    /up                                    # rails/health#show — load balancer / uptime check

POST   /api/v1/auth/sign_in                   # devise_for :users → api/v1/sessions#create; staff are always checked against Active Directory (the mock on local/staging, LDAPS on production): 401 generic, 503 when the directory is unavailable; a deactivated/suspended/discarded user's earlier JWT gets 401
DELETE /api/v1/auth/sign_out                  # api/v1/sessions#destroy
GET    /api/v1/auth/me                        # api/v1/sessions#me

PATCH  /api/v1/profile/locale                 # profiles#locale — current_user only
PATCH  /api/v1/profile/accept_terms           # profiles#accept_terms — current_user only, no body

POST   /api/v1/auth/brunei_id                 # brunei_id_sessions#create — mock only when BRUNEIID_MOCK_ENABLED=true
POST   /api/v1/auth/brunei_id/callback        # brunei_id_sessions#callback — audience-specific BruneiID OIDC callback

GET    /api/v1/permissions                    # permissions#index — full catalog, any authenticated user

GET    /api/v1/attachments/:signed_id         # attachments#show — 200 with the file bytes (Rails reads them from MinIO;
                                               # browsers never reach storage), authorized against whichever record owns
                                               # the blob. Send the JWT in Authorization: an <img src> cannot.
                                               # See docs/minio/FILE-ACCESS-SEQUENCE.md
```

---

## `admin/` — DoFi Officer + Jetty Manager

Controllers live under `Api::V1::Admin::*`.

### Users, roles and dictionaries (full CRUD)

```
/api/v1/admin/users                 index show create update destroy
/api/v1/admin/roles                 index show create update destroy
/api/v1/admin/dictionaries          index show create update destroy
/api/v1/admin/dictionary_groups     index show create update destroy
/api/v1/admin/dictionary_families   index show create update destroy
```

### `master_data/` — reference data (full CRUD)

```
/api/v1/admin/master_data/ports          index show create update destroy
/api/v1/admin/master_data/zones          index show create update destroy
/api/v1/admin/master_data/fishing_gears  index show create update destroy
/api/v1/admin/master_data/reasons        index show create update destroy
/api/v1/admin/master_data/nationalities  index show create update destroy
/api/v1/admin/master_data/positions      index show create update destroy
```

The fisherman side mounts the same six resources read-only under its own `master_data/` (below).

### `rocbn/` — company registry lookup for Add Profiling (`Api::V1::Admin::Rocbn::*`)

Read-only access to the external ROCBN registry (a separate MySQL table, never written to), gated by
`rocbn_companies.list` / `rocbn_companies.view` (`RocbnCompanyPolicy`). The `:id` is the registry's own row id
and must be numeric (anything else is a routing 404). Contract, mapping and setup:
[`../rocbn/company-lookup.md`](../rocbn/company-lookup.md).

```
/api/v1/admin/rocbn/companies    index show      # index needs q[company_name_cont] or q[rocbn_number_eq]
```

### `external_users/` — User Management → External Users (`Api::V1::Admin::ExternalUsers::*`)

One controller per tab, both gated by the one `external_users.*` permission (`ExternalUserPolicy`,
tab rows via `JettyManagerScope`/`FishermanScope`).

```
/api/v1/admin/external_users/jetty_managers    index show create update destroy
  POST   .../:id/deactivate
  POST   .../:id/reactivate

/api/v1/admin/external_users/fishermen         index show
  POST   .../:id/deactivate
  POST   .../:id/reactivate
```

### `approvals/` — review queues (`Api::V1::Admin::Approvals::*`)

```
/api/v1/admin/approvals/vessels                index show   (each vessel carries `images`: front/back/left/right,
                                                             nil or { url, filename } — fetching the bytes also needs
                                                             company_profiles.view)
  POST   .../:id/approve
  POST   .../:id/request_amendment

/api/v1/admin/approvals/crews                  index show
  POST   .../:id/approve
  POST   .../:id/request_amendment

/api/v1/admin/approvals/fishing_gears          index show
  POST   .../:id/approve
  POST   .../:id/request_amendment
  POST   .../:id/deactivate                    (sets active: false; approval_status is untouched)
  POST   .../:id/reactivate                    (sets active: true)

/api/v1/admin/approvals/documents              index show
  POST   .../:id/approve
  POST   .../:id/request_amendment

/api/v1/admin/approvals/manifests              index show update
  GET    .../tab_counts
  POST   .../:id/approve_port_out
  POST   .../:id/request_amendment_port_out
  POST   .../:id/approve_port_in
  POST   .../:id/request_amendment_port_in
```

### `company_profiles/` — dual-mounted with fisherman

Same controllers as the fisherman side (`controller: "/api/v1/company_profiles"` etc.); each
resource's own `Policy::Scope` decides what's visible per audience, not the route.

```
/api/v1/admin/company_profiles                       index show create update destroy
/api/v1/admin/company_profiles/bulk_renew_licenses    create (admin only)
/api/v1/admin/company_profiles/:id/fishing_gear_licenses   index create update (admin only)
/api/v1/admin/company_profiles/:id/contacts           create update destroy
/api/v1/admin/company_profiles/:id/vessels            index show create update destroy
  POST   .../:vessel_id/images            (images[front|back|left|right], replaces that slot)
  DELETE .../:vessel_id/images/:view      (view = front|back|left|right)
  /api/v1/admin/company_profiles/:id/vessels/:vessel_id/fishing_gears   full CRUD
/api/v1/admin/company_profiles/:id/crews              index show create update destroy
/api/v1/admin/company_profiles/:id/documents          index create update
```

### `manifests/` sub-resources — officer review only (read/verify, no create/edit)

Admin only reviews these (index/show + officer-only capture-report verify workflow); fisherman
owns creating/editing them (see `fisherman/manifests/` below). Both sides share read-only logic via
`Manifests::*` concerns in `app/controllers/concerns/manifests/`.

```
/api/v1/admin/manifests/:manifest_id/minor_fishermen              index
/api/v1/admin/manifests/:manifest_id/expense                      show
/api/v1/admin/manifests/:manifest_id/capture_reports               index show
  POST   .../:id/verify
  POST   .../:id/request_amendment
  /api/v1/admin/manifests/:manifest_id/capture_reports/:id/fish_capture_details     index show
  /api/v1/admin/manifests/:manifest_id/capture_reports/:id/fishing_gear_details     index show
```

---

## `fisherman/` — Fisherman PWA

Controllers live under `Api::V1::Fisherman::*`.

### `manifests` — full lifecycle

```
/api/v1/fisherman/manifests            index show create update destroy
  GET    .../tab_counts
  POST   .../:id/submit_port_out
  POST   .../:id/resubmit_port_out
  POST   .../:id/submit_port_in
  POST   .../:id/resubmit_port_in
  POST   .../:id/skip_capture_report
  GET    .../:id/offline_bundle
```

### `manifests/` sub-resources — fisherman owns create/update/resubmit

```
/api/v1/fisherman/manifests/:manifest_id/minor_fishermen           index create destroy
/api/v1/fisherman/manifests/:manifest_id/expense                   show create update
/api/v1/fisherman/manifests/:manifest_id/capture_reports            index show create update
  (create/update also accept a multipart `capture_report[photo]`; every response carries `photo`)
  POST   .../:id/resubmit
  /api/v1/fisherman/manifests/:manifest_id/capture_reports/:id/fish_capture_details    index show create update destroy
    POST   .../bulk_sync
  /api/v1/fisherman/manifests/:manifest_id/capture_reports/:id/fishing_gear_details    index show create update destroy
```

### Reference data — read-only

```
/api/v1/fisherman/master_data/ports          index show
/api/v1/fisherman/master_data/zones          index show
/api/v1/fisherman/master_data/fishing_gears  index show
/api/v1/fisherman/master_data/reasons        index show
/api/v1/fisherman/master_data/nationalities  index show
/api/v1/fisherman/master_data/positions      index show
/api/v1/fisherman/vessels                    index
/api/v1/fisherman/captains                   index
/api/v1/fisherman/crews                      index
/api/v1/fisherman/dictionaries               index
/api/v1/fisherman/dictionary_groups          index
/api/v1/fisherman/dictionary_families        index
```

### `company_profiles/` — dual-mounted with admin

Same controllers as the admin side above (`Policy::Scope`-gated); a fisherman can't create a company
profile — that's DoFI Company Profiling:

```
/api/v1/fisherman/company_profiles                     index show update destroy
/api/v1/fisherman/company_profiles/:id/contacts        create update destroy
/api/v1/fisherman/company_profiles/:id/vessels         index show create update destroy
  POST   .../:vessel_id/images            (images[front|back|left|right], replaces that slot)
  DELETE .../:vessel_id/images/:view      (view = front|back|left|right)
  /api/v1/fisherman/company_profiles/:id/vessels/:vessel_id/fishing_gears   full CRUD
/api/v1/fisherman/company_profiles/:id/crews           index show create update destroy
/api/v1/fisherman/company_profiles/:id/documents       index create update
```

---

## Controller module conventions

- `namespace :admin/:fisherman` → controller class under `Api::V1::Admin::*` / `Api::V1::Fisherman::*`.
- `scope module: "manifests"` (not bare nested `resources`) is required to route into the
  `Admin::Manifests::*` / `Fisherman::Manifests::*` controller modules — nested `resources` blocks
  alone only affect the URL/params, not the controller's module path.
- Rails' `resource :expense` (singular) still maps to the pluralized `ExpensesController`, per
  standard Rails convention — e.g. `app/controllers/api/v1/admin/manifests/expenses_controller.rb`.
- `company_profiles` and its nested resources are dual-mounted under both namespaces pointing at
  the *same* controllers (`controller: "/api/v1/company_profiles"`, an absolute path outside
  `admin`/`fisherman`) rather than duplicated — each resource's Pundit `Policy::Scope` is what
  actually differs per audience.
