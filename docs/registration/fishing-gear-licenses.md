# Fishing gear licenses

`fishing_gear_licenses` holds one row for each license a company has registered. `company_profiles` holds a copy of the
newest one, under older names that the profile endpoints still use:

| On screen | `fishing_gear_licenses` and its endpoints | `company_profiles` and its endpoints |
| --- | --- | --- |
| Fishing Gear License No. | `license_no` | `fisherman_card_no` |
| Fishing Gear License Issue Date | `issue_date` | `issue_date` |
| Fishing Gear License Expiry Date | `expiry_date` | `license_expiry_date` |

## Who sees which license

| Who | Sees |
| --- | --- |
| DoFi Officer | The newest license, even while it waits for the current one to expire |
| Fisherman | The license in force: the first one not expired, or the last one if all have expired |

Both read the same three profile fields. The license in force is worked out on each read (`CompanyProfile#current_fishing_gear_license`),
so nothing has to run on the expiry date. A license is valid through its expiry date, in Brunei time.

## Endpoints (officers only)

| Action | Request |
| --- | --- |
| Renew | `POST /api/v1/admin/company_profiles/:id/fishing_gear_licenses` with `{ "fishing_gear_license": { "license_no", "issue_date", "expiry_date" } }` |
| Correct the newest license | `PATCH /api/v1/admin/company_profiles/:id` |
| Past Applications tab (expired licenses) | `GET /api/v1/admin/company_profiles/:id/fishing_gear_licenses` |
| Import Data | `POST /api/v1/admin/company_profiles/bulk_renew_licenses` |

- **Renew with POST, not PATCH.** PATCH overwrites the newest license and the fisherman may see it at once.
- A renewal must expire later than the previous license, and only one can wait at a time.
- An expiry date before today, or before the issue date, is refused when it is set or changed.
- License fields in a fisherman's PATCH are ignored.

## Import Data

The frontend reads the sheet and sends JSON:

```json
{
  "dry_run": true,
  "licenses": [
    { "profile_number": "DOF-0001", "license_no": "FGL-003", "issue_date": "2027-01-01",
      "expiry_date": "2027-12-31" }
  ]
}
```

1. **Check**: send with `"dry_run": true`. Every row is checked and nothing is saved.
2. **Process**: send the same rows with `"dry_run": false`.

Success returns `{ "renewed": 12, "skipped": 88 }`. Rows equal to the newest license are skipped, so a full export can
be sent back, and sending it twice is harmless.

Any wrong row means nothing is saved (422). Every wrong row is listed, with its position in `licenses`:

```json
{ "status": "fail", "errors": [{ "index": 3, "profile_number": "DOF-0004", "messages": ["Fishing Gear License No. can't be blank"] }] }
```

At most 1,000 rows per request.

Export Data uses the list: `GET /api/v1/admin/company_profiles?q[registration_type_eq]=Commercial&q[approval_status_eq]=approved`,
at most 100 rows per page.
