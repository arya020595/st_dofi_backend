# Crew engagement type

Company Profiling crew create/update accepts `employment_type` (`employment` or `pvv`) and `visa_expiry_date`.
Existing records and requests that omit the type default to `employment`. Employment requires `ic_number`;
PVV requires `passport_number` and `visa_expiry_date`, and does not require `ic_number`. The existing
foreign-worker licence requirements for non-local nationalities continue to apply. The validation is shared
by all company profile types.

`POST /api/v1/admin/company_profiles/:company_profile_id/crews` example:

```json
{
  "crew": {
    "crew_name": "Example Crew",
    "employment_type": "pvv",
    "passport_number": "P1234567",
    "visa_expiry_date": "2028-12-31",
    "date_of_birth": "1995-01-01",
    "nationality": "Malaysian",
    "gender": "Male",
    "position_id": "<fisherman-position-id>",
    "foreign_worker_license_no": "FWL123",
    "foreign_worker_license_start_date": "2026-01-01",
    "foreign_worker_license_end_date": "2028-01-01"
  }
}
```

The same fields can be sent to `PATCH /api/v1/admin/company_profiles/:company_profile_id/crews/:id`.
Successful create returns HTTP 201 with `{ "status": "success", "data": { ... } }`; update returns HTTP 200.
Crew list/detail, fisherman crew list, and crew approval responses include `employment_type` and
`visa_expiry_date`. Invalid requests return HTTP 422, for example:

```json
{ "status": "fail", "errors": ["Passport number can't be blank", "Visa expiry date can't be blank"] }
```

Registered manifest crew are selected using `crew_ids`. The backend copies employment type, passport number,
visa expiry date and other identity fields from the approved profiling record into the manifest snapshot.
`registered_crew` also accepts a `companies_crew_id` without per-trip overrides; `ad_hoc_crew` supplies its own
details. PVV requires passport number and visa expiry date. Passport expiry is not collected by this flow.

## Crew already at sea

`GET /api/v1/fisherman/crews`, `/captains` and `/vessels` return `at_sea` (boolean) on every row. `true` means the crew
member or vessel is on a trip that has not ported in yet: show it disabled. Rows are never left out of the list. A draft
saved earlier may already contain someone who is now at sea, so the fisherman must still be able to remove them.

`submit_port_out`, `resubmit_port_out` and the Jetty Manager's `approve_port_out` enforce it with HTTP 422:

```json
{
  "status": "fail",
  "errors": [
    "Crew still at sea until their vessel ports in: Jefri bin Osman",
    "Vessels still at sea until they port in: Sinar Bahari 1"
  ]
}
```

The rule in full: [lifecycle-status.md](../manifests/lifecycle-status.md#crew-and-vessels-at-sea).
