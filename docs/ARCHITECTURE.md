# Architecture Overview

The orientation doc for this repo — how the app is layered, what runs where, and how the core
domain fits together. Each section links to the topic folder that covers it in depth; this doc
stays intentionally at the "one screen" level rather than duplicating those.

## Tech stack at a glance

| Concern                   | Choice                                                                                                |
| ------------------------- | ----------------------------------------------------------------------------------------------------- |
| Language / framework      | Ruby 3.4.13, Rails 8.1.3 (API-only, no views/assets)                                                   |
| Database                  | PostgreSQL, plus one external read-only MySQL table (the ROCBN company registry)                      |
| Background jobs / cache   | Solid Queue / Solid Cache — DB-backed, no Redis                                                       |
| Auth                      | Devise + devise-jwt (JWT sessions)                                                                    |
| Authorization             | Pundit (one policy per permission resource; scopes enforce row isolation)                             |
| Service layer             | dry-monads (`Success`/`Failure` results, not exceptions, for expected failure paths)                  |
| State machine             | AASM (e.g. `User#status`, manifest/approval lifecycles)                                               |
| Serialization             | Blueprinter                                                                                           |
| Search / pagination       | Ransack / Pagy                                                                                        |
| Audit trail / soft delete | Audited / Discard                                                                                     |
| File storage              | MinIO (self-hosted, S3-compatible) via Active Storage; Cloudinary kept only until migration completes |
| External identity         | BruneiID (government ID verification) via `Faraday`/`jwt` — OIDC, see §1                  |
| Monitoring                | Sentry (errors) + Lograge (structured JSON request logs)                                              |

Operational logs go to container stdout, viewed with `docker compose logs api -f`; requests and
responses are not persisted to a logging database. See [server logging](operations/server-logging.md)
and [log management](operations/log-management.md). Business audit history remains separate; sign-ins are part of it, see
[user activity audit](operations/user-activity-audit.md).

## 1. System context

Who the app talks to, and how.

```mermaid
graph LR
    FE["Frontend<br/>(separate repo)"]
    API["DoFi Backend<br/>Rails 8.1.3 API-only"]
    DB[("PostgreSQL<br/>+ Solid Queue/Cache")]
    REG[("ROCBN registry<br/>external MySQL, read-only")]
    MINIO[("MinIO<br/>self-hosted S3-compatible storage")]
    BID["BruneiID<br/>gov identity verification"]
    SENTRY["Sentry<br/>error monitoring"]
    GH["GitHub Actions<br/>CI/CD"]
    GHCR[("GHCR<br/>image registry")]

    FE -->|HTTPS, JWT bearer token| API
    API --> DB
    API -->|"SELECT only, company lookup"| REG
    API -->|SigV4 signed, uploads/downloads| MINIO
    FE -.->|presigned / direct public URLs| MINIO
    API -->|OIDC code exchange + signed ID token<br/>BruneiId::OidcHttpClient| BID
    API -->|errors, 10% trace sampling| SENTRY
    GH -->|build & push image| GHCR
    GH -->|SSH, pull + migrate + up| API
```

BruneiID verifies external identity through OIDC discovery, authorization-code exchange with PKCE,
and signed ID-token validation against JWKS, issuer, audience, expiry, and nonce. The callback
resolves only Fisherman or Jetty Manager accounts provisioned before login; it never trusts a
frontend-supplied IC number as verification. See
[`docs/registration/testing-brunei-id-login.md`](registration/testing-brunei-id-login.md) for testing.

Developers can separately enable mock IC login with `BRUNEIID_MOCK_ENABLED=true` on local/staging.
The flag defaults to disabled and production sets it to `false`. Mock and OIDC use the same
audience-specific account resolver; only OIDC contacts the provider. The mock has its own stdout
event and never acts as a fallback for failed real authentication.

## 2. Deployment topology

Staging is one server; production is three separate government-provided servers. Both are
generalized here — see [`docs/minio/MINIO.md`](minio/MINIO.md) §2 for why MinIO specifically is
loopback-only + reverse-proxied, and [`docs/ci-cd/CI-CD-SETUP.md`](ci-cd/CI-CD-SETUP.md) for the
full CI/CD pipeline.

```mermaid
graph TB
    subgraph Staging["Staging — single server"]
        SPROXY["host nginx<br/>reverse proxy"]
        SAPI["api container"]
        SJOBS["jobs container<br/>Solid Queue"]
        SDB[("db container<br/>Postgres")]
        SMINIO[("minio container<br/>127.0.0.1 only")]
        SPROXY --> SAPI
        SPROXY -.->|image URLs| SMINIO
        SAPI --> SDB
        SJOBS --> SDB
        SAPI --> SMINIO
        SJOBS --> SMINIO
    end
    SFE["Frontend"] -->|"HTTPS :3012"| SPROXY

    subgraph Production["Production — 3 dedicated government servers"]
        subgraph PBackend["Backend server"]
            PPROXY["reverse proxy<br/>host nginx or nginx sidecar"]
            PAPI["api container"]
            PJOBS["jobs container"]
            PMINIO[("minio container<br/>127.0.0.1 only")]
            PPROXY --> PAPI
            PPROXY -.->|image URLs| PMINIO
            PAPI --> PMINIO
            PJOBS --> PMINIO
        end
        subgraph PDBServer["Database server (dedicated)"]
            PDB[("PostgreSQL")]
        end
        subgraph PFEServer["Frontend server (separate repo)"]
            PFE["Frontend app"]
        end
        PAPI -->|"DATABASE_HOST, private network + TLS"| PDB
        PJOBS -->|"DATABASE_HOST"| PDB
        PFE -->|HTTPS| PPROXY
    end
```

Key differences from staging: production's `docker-compose.production.yml` has **no `db:`
service** at all (the database server is entirely outside this repo's compose files), and its
`deploy` job is gated behind a GitHub `production` Environment requiring human approval —
staging deploys on every push to `develop`, production only on `main` plus a reviewer sign-off.

## 3. Layered application architecture

Every request flows through the same six layers, each with exactly one job
(enforced in [`CLAUDE.md`](../CLAUDE.md); the canonical shape for each layer and when to reach for a
Query object vs. a service is worked through in
[`docs/architecture/thin-controllers-and-query-objects.md`](architecture/thin-controllers-and-query-objects.md)):

```mermaid
graph LR
    C["Controller<br/>app/controllers<br/>parse params, authorize, call a service/query, render"]
    P["Policy<br/>app/policies<br/>Pundit — authorization only, no side effects"]
    S["Service<br/>app/services<br/>business logic — dry-monads Success/Failure"]
    Q["Query<br/>app/queries<br/>read-only SQL/ActiveRecord construction"]
    M["Model<br/>app/models<br/>associations, validations, scopes"]
    B["Blueprint<br/>app/blueprints<br/>Blueprinter — response shaping only"]

    C -->|"authorize"| P
    C -->|"call(...) — business workflow"| S
    C -->|"call(...) — pure read"| Q
    S -->|"reads via Query"| Q
    Q -->|"reads"| M
    S -->|"writes"| M
    C -->|"render_as_hash"| B
    B -->|"reads"| M
```

### Authorization contract

Authorization is modeled by permission resource, not controller namespace, audience, or model name.
A model may therefore have more than one policy when it participates in distinct capabilities:
`ManifestPolicy` owns `manifests.*`, while `ManifestApprovalPolicy` owns
`manifest_approvals.*`. The controller selects the alternate policy explicitly; neither policy may
reference the other's resource.

Every concrete policy must directly inherit `ApplicationPolicy` and provide one private literal
`permission_resource`. Every canonical catalog resource must have exactly one owning policy:

```ruby
class DashboardPolicy < ApplicationPolicy
  private

  def permission_resource = "dashboard"
end
```

`ApplicationPolicy` owns the standard mapping:

| Pundit predicate | Permission action |
| ---------------- | ----------------- |
| `index?`         | `list`            |
| `show?`          | `view`            |
| `create?`        | `create`          |
| `update?`        | `update`          |
| `destroy?`       | `delete`          |

Custom predicates use the same action name through `permitted?`, while record/state checks follow
the permission check. For example, `verify?` checks only
`capture_report_verifications.verify`; `request_amendment?` checks only
`capture_report_verifications.request_amendment`.

The following are forbidden and enforced by `bin/rbac-lint` plus policy contract tests:

- permission resource constants or multiple resources in one policy;
- cross-resource or multi-code fallback authorization;
- audience-prefixed policy actions such as `fisherman_update?`;
- platform-selected resources such as `PlatformScopedResource`;
- concrete-policy inheritance, which can silently reuse a parent's permission namespace;
- direct `user.permission?` calls outside `ApplicationPolicy`.

Platform routing and action authorization are separate from row visibility. Route audience rejects
the wrong application surface, the policy predicate checks exactly one capability, and
`Policy::Scope#resolve` applies company/tenant isolation. Alternative workflow policies use explicit
`policy_class:` and `policy_scope_class:` at the controller call site.

Every shared policy protecting tenant-owned data must also define a per-record `owns_record?` guard
(bypassed for `dofi_officer_platform?`), independent of any Scope-level or controller-level filtering —
see [`docs/rbac/platform-company-isolation.md`](rbac/platform-company-isolation.md) §4.5/§6 for the
pattern and the enforced regression test.

`Permission::Catalog` is the only live definition of permission code, action, platform scope,
section, label, and ordering. Seeds persist that catalog and role mutation accepts only catalog codes
available to the role's platform. Legacy codes may remain temporarily in the database during an
expand/cutover/contract rollout, but are never returned by the permission endpoint or accepted by
role create/update. See [`docs/rbac/permission-catalog.md`](rbac/permission-catalog.md) for the
catalog's shape and how the permission list is rendered from it.

### A concrete request, end to end

`POST /api/v1/fisherman/manifests` — a fisherman filing a new manifest:

```mermaid
sequenceDiagram
    participant FE as Frontend
    participant Ctrl as Fisherman::ManifestsController#create
    participant Pol as ManifestPolicy#create?
    participant Svc as Manifests::Create
    participant SetCrew as Manifests::SetCrew
    participant Mod as Manifest (ActiveRecord)
    participant BP as ManifestDetailBlueprint

    FE->>Ctrl: POST /api/v1/fisherman/manifests
    Ctrl->>Pol: authorize Manifest
    Pol-->>Ctrl: allowed
    Ctrl->>Svc: Manifests::Create.call(params, company_profile:, actor:)
    Svc->>Mod: build (vessel/captain snapshot, server-derived company_profile)
    alt vessel & captain approved, save succeeds
        Svc->>Mod: manifest.save! (transaction)
        Svc->>SetCrew: SetCrew.call(manifest, crew_ids:, ad_hoc_crew:)
        Svc-->>Ctrl: Success(manifest)
        Ctrl->>BP: ManifestDetailBlueprint.render_as_hash(manifest)
        BP-->>Ctrl: JSON hash
        Ctrl-->>FE: 201 Created
    else invalid (unapproved vessel/captain, validation failure)
        Svc-->>Ctrl: Failure(manifest)
        Ctrl-->>FE: 422 Unprocessable Content
    end
```

Source: [`app/controllers/api/v1/fisherman/manifests_controller.rb`](../app/controllers/api/v1/fisherman/manifests_controller.rb),
[`app/services/manifests/create.rb`](../app/services/manifests/create.rb).

### A recurring pattern: create → approve → resubmit

Four resource families — `CompaniesVessels`, `CompaniesCrews`, `CompaniesFishingGears`, and
`Manifests` — each go through an identical lifecycle, serviced by
near-identical service classes (`create`/`update`/`approve`/`request_amendment`/`resubmit`):

```mermaid
stateDiagram-v2
    [*] --> pending: create
    pending --> approved: approve
    pending --> amendment_requested: request_amendment
    amendment_requested --> pending: resubmit
```

One recurring engine, applied independently per resource type via each resource's own policy/service
pair rather than one shared conditional (Open/Closed — see `CLAUDE.md`'s SOLID section).

### External users and audience-aware QR

No external account is self-registered or approved: a DoFi Officer provisions every one, and
User Management → External Users only deactivates/reactivates them afterwards. The two audiences
intentionally keep different lifecycle columns:

```mermaid
graph TB
    OFFICER["DoFi Officer"]
    FISH["Fisherman<br/>Company Profiling Owner/Admin"]
    JETTY["Jetty Manager<br/>External Users → Jetty Manager"]

    OFFICER -->|"provisions"| FISH
    OFFICER -->|"creates"| JETTY
    FISH -->|"users.fisherman_status"| FISHSTATE["claimable -> active (BruneiID claim)<br/>active <-> suspended, revoked"]
    JETTY -->|"users.status"| JETTYSTATE["active <-> inactive"]
```

Company Profiling Owner/Admin users (`provisioning_source: dofi_company_profile`) and Fisherman User
Management teammates both start `claimable`; the first QR + BruneiID scan claims the account. Jetty
Managers start `active` and log in on their first scan.

QR + BruneiID is shared infrastructure, but identity resolution is audience-aware:

- Fisherman QR resolves only eligible Fisherman accounts; an unknown IC is terminal
  (`fisherman_account_not_provisioned`).
- Jetty Manager QR resolves only users with the system Jetty Manager role; an unknown IC is terminal
  (`jetty_manager_account_not_provisioned`).
- Create/provision/correction paths still enforce global `normalized_ic_number` uniqueness across all
  kept users. That invariant is not used as a global login router.

## 4. Domain / entity overview

Simplified — grouped by area, not every column on all ~27 models. `db/schema.rb` is the source of
truth for exact columns; this is for orientation.

```mermaid
erDiagram
    Role ||--o{ User : "has"
    Role }o--o{ Permission : "granted via PermissionRole"
    CompanyProfile ||--o{ Role : "owns (fisherman-platform roles)"
    CompanyProfile ||--o{ User : "registers"
    CompanyProfile ||--o{ CompanyProfileContact : "Owner / Admin"
    CompanyProfile ||--o{ CompaniesVessel : "owns"
    CompanyProfile ||--o{ CompaniesCrew : "employs"
    CompanyProfile ||--o{ CompaniesFishingGear : "owns"
    CompanyProfile ||--o{ Manifest : "files"

    User ||--o{ Manifest : "created_by"
    Manifest }o--|| CompaniesVessel : "uses"
    Manifest }o--o| CompaniesCrew : "captain"
    Manifest }o--o{ CrewManifest : "crew aboard"
    Manifest ||--o| ManifestExpense : "has"
    Manifest ||--o{ CaptureReport : "has"
    Manifest }o--|| Port : "port_out / port_in"
    Manifest }o--o| Zone : "fishing zone"

    CaptureReport ||--o{ FishCaptureDetail : "has"
    CaptureReport ||--o{ FishingGearDetail : "has"
    CaptureReport }o--o| Zone : "zone"
```

**Master/reference data** — `Port`, `Zone`, `FishingGear`, `Nationality`, `Position`, `Dictionary`
(fish-species photos, public bucket — see [`docs/minio/MINIO-WHY-TWO-BUCKETS.md`](minio/MINIO-WHY-TWO-BUCKETS.md))
are lookup tables referenced from many places above (`Manifest.port_out`, `CaptureReport.zone`, etc.)
rather than owned by any one domain area. All six
share the same CRUD/search shape — see [`docs/api/master-data.md`](api/master-data.md) and
[`docs/api/search-filter-sort-pagination.md`](api/search-filter-sort-pagination.md). Because these
are editable after the fact, `Manifest`/`CrewManifest`/`CompaniesFishingGear` and friends freeze the
fields that matter onto their own rows rather than only holding the foreign key — see
[`docs/data-model/denormalized-snapshots.md`](data-model/denormalized-snapshots.md).

## Where to go deeper

- [`docs/architecture/`](architecture/) — canonical shape for controllers, Query objects, and
  persisted aggregates; the worked example behind `CLAUDE.md`'s mandatory contract
- [`docs/rbac/`](rbac/) — role-based access control: platform/company isolation, authorization vs.
  isolation, permissions model
- [`docs/registration/`](registration/) — actors, roles, registration & approval flow
- [`docs/manifests/`](manifests/) — which Port-Out / Port-In / Capture Report steps need approval, per
  fisherman category
- [`docs/api/`](api/) — frontend-facing request/response contracts
- [`docs/data-model/`](data-model/) — denormalized historical snapshots vs. live master-data references
- [`docs/rocbn/`](rocbn/) — the external ROCBN company registry: read-only MySQL connection, Docker stand-in,
  and the Add Profiling company lookup
- [`docs/minio/`](minio/) — file storage architecture & setup
- [`docs/ci-cd/`](ci-cd/) — CI/CD & deployment
- [`docs/incidents/`](incidents/) — postmortems & dated test reports
- [`CLAUDE.md`](../CLAUDE.md) — the layering/SOLID rules this doc's diagrams illustrate
