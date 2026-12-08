# DoFi Backend (FINS — Capture Fisheries Module)

API-only Rails backend for the FINS Capture Fisheries module: vessels, crews, manifests, capture reports, and related reference data.

## Stack

- Ruby 3.4.13 / Rails 8.1.3 (API-only)
- PostgreSQL, plus one external read-only MySQL table (the ROCBN company registry, [`docs/rocbn/company-lookup.md`](docs/rocbn/company-lookup.md))
- Solid Queue / Solid Cache (DB-backed, no Redis)
- Devise + devise-jwt for authentication, Pundit for authorization
- dry-monads for the service layer, Blueprinter for serialization
- Pagy + Ransack for pagination/search, Audited + Discard for audit trail/soft delete
- MinIO (S3-compatible) for file storage, Sentry + Lograge for monitoring/logging

Server logs: `docker compose logs api -f` (workers: `docker compose logs jobs -f`). See
[server logging](docs/operations/server-logging.md) and
[log management](docs/operations/log-management.md).

## Cross-platform line endings

This repo's `.gitattributes` and `.editorconfig`/`.vscode` settings are the source of truth for
line endings — they force LF on `bin/*` and other text files on checkout, regardless of your OS
or Git config (notably Windows' common `core.autocrlf=true` default). This matters because the
dev Docker workflow bind-mounts the repo and execs `bin/*` scripts directly — a CRLF shebang
breaks with `env: 'ruby\r': No such file or directory`.

- New clones just work — nothing to configure, no `dos2unix`, no VS Code settings to change.
- An existing local clone that predates `.gitattributes` needs a one-time
  `git add --renormalize .` (or a fresh clone) to fix already-checked-out files.
- If you forget and run `docker compose up` anyway, the container fails fast on start with the
  exact fix to run, instead of the opaque shebang error above.

## Option A: Run with Docker (recommended)

Requires Docker and Docker Compose. No local Ruby/PostgreSQL installation needed.

1. Copy the env file and fill in any secrets you need (MinIO, Sentry, BruneiID, etc.):

   ```bash
   cp .env.example .env
   ```

2. Build and start the stack (API + Solid Queue worker + PostgreSQL + the ROCBN registry MySQL):

   ```bash
   docker compose up --build
   ```

3. The `api` container runs `bin/rails db:prepare` automatically on every start, so the database
   is ready as soon as `docker compose up` finishes. Seed reference data once:

   ```bash
   docker compose exec api bin/rails db:seed
   ```

4. The API is available at `http://localhost:3000`. Health check: `http://localhost:3000/up`.

5. The Add Profiling company lookup reads an external ROCBN registry, stood in for locally by the `rocbn-mysql`
   container (its first start creates the table and the accounts). Load the synthetic companies once, and check the
   connection any time:

   ```bash
   docker compose exec -e ROCBN_ALLOW_SEED=yes api bin/rails rocbn:seed   # idempotent; refuses anything but a local, synthetic MySQL
   docker compose exec api bin/rails rocbn:check                          # read-only diagnostics
   ```

   Setup, endpoints and production wiring: [`docs/rocbn/company-lookup.md`](docs/rocbn/company-lookup.md). The test
   suite needs this container running too (its own database, `tdd_db_test`, is created with it).

Useful commands:

```bash
docker compose exec api bundle install          # Install/update gems after a Gemfile change
docker compose exec api bin/rails console       # Rails console
docker compose exec api bin/rails test          # Run the test suite
docker compose exec api bin/rails db:migrate    # Run migrations
docker compose logs -f api jobs                 # Tail logs
docker compose down                             # Stop the stack
```

Source code is bind-mounted into the `api`/`jobs` containers, so local edits are picked up without rebuilding. If you only added/bumped a gem, `docker compose exec api bundle install` is usually enough and is faster than a rebuild. Rebuild the image when `Dockerfile.dev` itself changes, or if `bundle install` inside the container doesn't pick up the change:

```bash
docker compose up --build
```

### Production-style image (local test only)

`docker-compose.production.local.yml` builds the production image (`Dockerfile.production`) and expects a `.env.production` file plus `RAILS_MASTER_KEY` (from `config/master.key`) to decrypt credentials. This is for testing the production image locally — it is not deployed anywhere:

```bash
docker compose -f docker-compose.production.local.yml up --build
```

### Deployment (staging)

`develop` auto-deploys to staging via `.github/workflows/cd-staging.yml`, which copies `docker-compose.staging.yml` to the server and renames it to `docker-compose.yml` there (so `docker compose` picks it up by default — no `-f` flag needed for ad-hoc commands run directly on the server), then runs it against a `.env` that already lives there (not managed by CI). If a frontend gets a browser CORS error calling the staging API (no `Access-Control-Allow-Origin` on the response), that frontend's origin is missing from `CORS_ORIGINS` in the server's `.env` — add it (see `.env.example`) and restart the `api` container; `rack-cors` only reads this at boot.

### Deployment (production — 4 dedicated servers)

Production runs on four separate government-provided servers: a backend server (nginx on the host, plus the Rails `api` and `jobs` in Docker), a file-storage server (MinIO), a database server (native PostgreSQL 16) and a frontend server (a separate repo, not part of this one). The servers are on the client's private network, reached only through Delinea.

`main` does **not** auto-deploy. [`.github/workflows/cd-production.yml`](.github/workflows/cd-production.yml) runs the tests and security checks, then builds `Dockerfile.production` and pushes the image to GHCR as `ghcr.io/arya020595/st_dofi_backend:production` and `:<git sha>`. GitHub never connects to the servers (the SSH `deploy` job in that workflow is switched off). An authorized engineer then pulls the image on the backend server through Delinea and restarts it (`docker compose pull`, `run --rm api bin/rails db:prepare`, `up -d`). Building the image on the server is an emergency fallback only. Server setup, release, rollback and the fallback: [`deploy/production/backend/README.md`](deploy/production/backend/README.md) and [`docs/ci-cd/PRODUCTION-DEPLOY-CHECKLIST.md`](docs/ci-cd/PRODUCTION-DEPLOY-CHECKLIST.md); the design and firewall requests: [`docs/architecture/production-4-server-architecture.md`](docs/architecture/production-4-server-architecture.md).

The backend server's `.env` must point `DATABASE_HOST`/`DATABASE_PORT` at the separate database server (see `deploy/production/backend/.env.example`), and `CORS_ORIGINS`/`CABLE_ALLOWED_ORIGINS` at the frontend's real origin. The database and storage servers are set up by hand and are not managed by CI/CD.

File storage on both staging and production is self-hosted MinIO rather than Cloudinary, split across **two buckets with different access models** — a private bucket (no anonymous access, downloads via presigned URL, e.g. `CompaniesDocument` company registration/licence PDFs) and a public-read bucket (anonymous `GetObject` only, e.g. `Dictionary` images) — see `docs/minio/MINIO.md` §2 for the full rationale and `config/storage.yml`/the `MINIO_*` keys in `.env.example` for the config. Cloudinary is kept temporarily as a legacy service so existing attachments keep resolving during the cutover; run `bin/rails dictionaries:migrate_images_to_minio` (add `DRY_RUN=1` to preview) to copy existing `Dictionary` images onto MinIO before removing the `cloudinary` gem and its config.

## Option B: Run manually with Rails

Requires locally installed:

- Ruby 3.4.13 (see `.ruby-version`; a version manager such as `rbenv`/`asdf`/`mise` is recommended)
- PostgreSQL
- `libpq`, `libvips` (native deps for `pg` and `image_processing`)

1. Install dependencies:

   ```bash
   bundle install
   ```

2. Configure environment variables:

   ```bash
   cp .env.example .env
   # edit .env with your local DB credentials and any third-party keys
   ```

3. Create and migrate the database, then seed reference data:

   ```bash
   bin/rails db:prepare
   bin/rails db:seed
   ```

   Or simply run `bin/setup`, which installs gems, prepares the database, and starts the server in one step.

4. Start the app:

   ```bash
   bin/dev
   ```

   This starts the Rails server on `http://localhost:3000`.

5. Start the background job worker (Solid Queue) in a separate terminal:

   ```bash
   bin/jobs
   ```

## Common commands

Run these with `bin/rails`/`bundle` directly (Option B), or prefix with `docker compose exec api` (Option A).

### Gems

```bash
bundle install              # install/update gems from Gemfile.lock
bundle update <gem>         # bump a single gem
bundle exec <command>       # run any command in the bundle context (rarely needed; bin/rails already does this)
```

### Database & migrations

```bash
bin/rails db:prepare                    # create db (if needed) + run pending migrations
bin/rails db:migrate                    # run pending migrations
bin/rails db:rollback                   # undo the last migration
bin/rails db:rollback STEP=3            # undo the last 3 migrations
bin/rails db:migrate:status             # show which migrations have run
bin/rails db:reset                      # drop, recreate, migrate, and seed
bin/rails generate migration AddFooToBars foo:string   # create a new migration in db/migrate
```

### Resetting & reseeding the database

`bin/rails db:reset` drops, recreates, migrates, and seeds in one step (Option B, or Option A once the caveat below is handled). If you only want to wipe and reload seed data without touching the schema, use `db:seed:replant` instead (see [Seeding](#seeding)).

Under Docker (Option A), the `jobs` container (Solid Queue worker) keeps a connection open to the `*_queue` database, which makes `db:drop`/`db:reset` fail with `PG::ObjectInUse: database "..._queue" is being accessed by other users`. Stop it first, then restart it after reseeding:

```bash
docker compose stop jobs
docker compose exec api bin/rails db:reset      # or: db:drop db:create db:migrate db:seed
docker compose start jobs
```

### Seeding

```bash
bin/rails db:seed                       # load db/seeds.rb (idempotent, safe to re-run)
bin/rails db:seed:replant                # truncate seed-relevant tables, then reseed
RAILS_ENV=test bin/rails db:seed:replant # reseed the test database (what bin/ci runs)
```

Seed files live in `db/seeds/*.rb` and are loaded by `db/seeds.rb`; add a new seed module there and append it to `reference_seed_files` (needed everywhere) or `demo_seed_files` (skipped on production, where `DEPLOY_ENV=production`).

### Rake / custom tasks

```bash
bin/rails -T                            # list all available rake tasks
bin/rails <namespace>:<task>            # run a specific task, e.g. bin/rails solid_queue:start
bin/rails generate task <namespace> <task1> <task2>   # scaffold a new rake task under lib/tasks
```

### Fishing gear master data (CSV import)

The fishing gear master list lives in [`db/data/fishing_gears.csv`](db/data/fishing_gears.csv). To add or change a gear, edit the CSV, merge it, deploy, and then run the import:

```bash
# Docker: preview first. Nothing is saved.
docker compose exec -e DRY_RUN=1 api bin/rails fishing_gears:import
# or pass DRY_RUN as a rake argument instead:
docker compose exec api bin/rails fishing_gears:import DRY_RUN=1

# Docker: run it for real
docker compose exec api bin/rails fishing_gears:import

# Option B (manual Rails)
DRY_RUN=1 bin/rails fishing_gears:import
bin/rails fishing_gears:import
bin/rails fishing_gears:import FILE=path/to/other.csv   # read a different CSV
```

`-e DRY_RUN=1` must come before the service name. `docker compose exec api DRY_RUN=1 ...` fails, because Docker treats `DRY_RUN=1` as the program to run.

How the import behaves:

- A row matches an existing gear by name, ignoring case. Any other name creates a new gear.
- Gears that are missing from the CSV are listed in the output and never deleted.
- If any row has an error (an unreadable fee or size, a missing column, or a name that appears twice), nothing is saved and the output gives the CSV line of each error.
- Running it again with the same CSV changes nothing.

### Console & misc generators

```bash
bin/rails console                       # interactive Rails console
bin/rails runner "SomeClass.do_thing"   # run a one-off snippet in app context
bin/rails generate model Foo bar:string # generate a model + migration
bin/rails generate controller foos      # generate a controller
bin/rails routes                        # print all routes
```

## Running tests

```bash
bin/rails test
```

## Full CI check (style, security, tests)

```bash
bin/ci
```

Runs, in order: `bin/setup`, `bin/rubocop`, `bin/bundler-audit`, `bin/brakeman`, `bin/rails test`, and a test-environment seed replay.

## Code style

See [CLAUDE.md](CLAUDE.md) for the architectural and coding conventions (SOLID principles, layering, naming) followed in this codebase.

## Documentation

Start with the [Architecture overview](docs/ARCHITECTURE.md) — system context, deployment
topology, layered request flow, and the core domain model, all in one place. Everything else in
`docs/` is organized into one folder per topic — the folder itself is the grouping, not just this
list:

```
docs/
├── ARCHITECTURE.md  system context, deployment topology, layers, domain model — start here
├── rbac/            role-based access control: platform/company isolation & authorization
├── registration/    actors, roles, provisioning & login flow
├── api/             frontend-facing request/response contracts
├── rocbn/           external ROCBN company registry (read-only MySQL) and the Add Profiling lookup
├── minio/           MinIO/file-storage architecture & setup
├── ci-cd/           CI/CD & deployment
└── incidents/       postmortems and dated test reports
```

### [`docs/rbac/`](docs/rbac/) — role-based access control

- [RBAC: Platform & Company Isolation](docs/rbac/platform-company-isolation.md) — how authorization (`platform_scope`) and multi-tenant isolation (`company_profile_id`) work across the DoFi Officer and Fisherman platforms: architecture, diagrams, request flows, security invariants, and how to extend the system with a new permission, role, or platform.

### [`docs/registration/`](docs/registration/) — actors, roles & registration flow

- [Business flow — actors, roles & lifecycles](docs/registration/business-flow.md) — who the three actors are (DoFi Officer, Jetty Manager, Fisherman), how each gets an account, who approves what, and the reasoning behind non-obvious decisions (`Role#kind`, single-role model, why passwords are never manually chosen).
- [Registration flow](docs/registration/registration-flow.md) — endpoint request/response contracts for Jetty Manager creation, Fisherman provisioning, and login, for all three actors.
- [Testing BruneiID login](docs/registration/testing-brunei-id-login.md) — OIDC, optional local/staging mock flag, and provisioned-account outcomes.
- [Active Directory integration requirements](docs/registration/active-directory-integration-requirements.md) — information the AD, network, security, product, and application teams must provide before DoFi Officer AD login is designed, developed, and tested.

### [`docs/api/`](docs/api/) — frontend-facing API contracts

- [Locale (EN/MS) contract](docs/api/locale.md) — `Accept-Language` header contract, saving a preferred locale.
- [Master data API](docs/api/master-data.md) — CRUD contract for reference/lookup resources (Port, Zone, Fishing Gear, Nationality, Position, Reason).
- [Search, filter, sort & pagination contract](docs/api/search-filter-sort-pagination.md) — how the frontend should call list (`index`) endpoints (Ransack query params + Pagy pagination).
- [Rate limiting](docs/api/rate-limiting.md) — who is limited and how much, and what a client should do with a `429`.
- [Postman collection](postman/DoFi-Backend.postman_collection.json)

### [`docs/rocbn/`](docs/rocbn/) — ROCBN company registry lookup

- [ROCBN company lookup](docs/rocbn/company-lookup.md) — the read-only secondary MySQL connection, the Docker stand-in and its guarded seed, the search and detail endpoints, the Add Profiling field mapping, the read-only layers, and how to switch to the production MySQL.

### [`docs/minio/`](docs/minio/) — MinIO / file storage

- [MinIO guide](docs/minio/MINIO.md) — architecture and flow diagrams, how it's used and implemented, setup/start/stop for local, staging, and production, and the Cloudinary migration/cutover checklist. Start here.
- [Why two MinIO buckets?](docs/minio/MINIO-WHY-TWO-BUCKETS.md) — the reasoning behind the public/private bucket split (not just the mechanics) — read this first if you're new to the storage architecture.
- [MinIO two-bucket migration runbook](docs/minio/MINIO-TWO-BUCKET-SETUP.md) — what changed moving to the public/private bucket split, and step-by-step instructions to test it locally against real MinIO and roll it out to staging/production.
- [MinIO public proxy setup tutorial](docs/minio/MINIO-PUBLIC-PROXY-SETUP.md) — step-by-step guide for making MinIO URLs (both the private bucket's presigned and the public bucket's plain) reachable from a browser (host nginx or Docker-only options), including the `$host` vs `$http_host` pitfall.
- [MinIO FAQ](docs/minio/MINIO-FAQ.md) — answers to common questions once you're actually working with the setup: is the reverse proxy mandatory, is there an admin dashboard, can a CDN sit in front of the public bucket.

### [`docs/ci-cd/`](docs/ci-cd/) — CI/CD & deployment

- [CI/CD setup guide](docs/ci-cd/CI-CD-SETUP.md) — how the GitHub Actions workflows and Docker Compose deploy files fit together; also a general template for standing up CI/CD on a new service.

### [`docs/incidents/`](docs/incidents/) — postmortems & dated test reports

- [MinIO presigned URL postmortem (2026-07-27)](docs/incidents/POSTMORTEM-2026-07-27-minio-presigned-url.md) — incident writeup for `image_url` pointing at MinIO's internal Docker address instead of a public one.
- [MinIO staging test report (2026-07-28)](docs/incidents/MINIO-STAGING-TEST-REPORT-2026-07-28.md) — real test results against the staging server, two bugs found and fixed (stale container env, missing `s3:ListBucket` breaking image deletes), and a self-test guide for staging/production.
- [Staging login 405 issue](docs/incidents/staging-login-405-issue.md) — `405` on admin login traced to the staging frontend posting to its own origin instead of the API.
