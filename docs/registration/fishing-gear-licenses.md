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

The frontend reads the sheet and sends JSON. `check_only` decides whether anything is saved:

1. **Check**: send with `"check_only": true`. Every row is checked and nothing is saved.
2. **Process**: send the same rows with `"check_only": false`. Good rows are saved. This is also what happens when
   `check_only` is left out.

```json
{
  "check_only": true,
  "licenses": [
    { "rocbn_no": "RC0012345", "license_no": "FGL-003", "issue_date": "2027-01-01", "expiry_date": "2027-12-31" },
    { "owner_ic_no": "01-192839", "license_no": "", "issue_date": "2027-01-01", "expiry_date": "2027-12-31" }
  ]
}
```

| Registration type | Found by |
| --- | --- |
| Commercial, Small-Scale (Company) | `rocbn_no` |
| Small - Scale (Full-Time), Small - Scale (Part-Time) | `owner_ic_no`, since they have no ROCBN |

`rocbn_no` is used when it is filled in, otherwise `owner_ic_no`, so both can be sent for every row. Hyphens and spaces in
the IC number do not matter.

Both steps return the same report: when checking, `renewed_count` is how many rows would be renewed. The response is
**200 even when some rows failed**, so look at `failed_count`:

```json
{
  "status": "success",
  "data": {
    "renewed_count": 1,
    "skipped_count": 0,
    "failed_count": 1,
    "failed_rows": [
      {
        "row_index": 1,
        "rocbn_no": null,
        "owner_ic_no": "01-192839",
        "license_no": "",
        "issue_date": "2027-01-01",
        "expiry_date": "2027-12-31",
        "errors": ["Fishing Gear License No. can't be blank"]
      }
    ]
  }
}
```

- `failed_rows` holds the values as they were sent. Build the correction sheet from it; only those rows need importing
  again.
- `row_index` is the position in `licenses`, starting at 0.
- `skipped_count` counts rows equal to the newest license, so importing the same sheet twice is harmless.
- Every changed row is a renewal. Typos are corrected with PATCH.

Besides the renewal errors above, a row can fail with:

| Message | Meaning |
| --- | --- |
| `A ROCBN No. or an owner IC No. is required` | Both are blank |
| `No company profile was found with this ROCBN No.` (or `owner IC No.`) | Not registered, or removed |
| `More than one company profile has this ROCBN No.` (or `owner IC No.`) | Renew these one at a time |
| `The same company profile is in more than one row` | None of those rows is saved |

At most 1,000 rows per request. More returns 422 with `"errors": ["At most 1000 rows can be imported at once"]`.

Export Data uses the list: `GET /api/v1/admin/company_profiles?q[registration_type_eq]=Commercial&q[approval_status_eq]=approved`,
at most 100 rows per page.
Put `rocbn_no` and `owner_profile.ic_no` in the sheet, so its rows can be imported again.
