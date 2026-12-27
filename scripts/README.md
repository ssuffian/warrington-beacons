# Data tools

Run commands from the repository root. The detailed recipes are in
[the master-sheet workflow](../docs/data/master-sheet.md); publishing is described
in [publishing trail data](../docs/data/publishing.md).

## Routine workflows

| Tool | Purpose |
|---|---|
| `master_sheet.py` | Validate Sheet data and generate atomic release candidates |
| `import_google_earth_kml.py` | Import Earth geometry while preserving stable IDs and metadata |
| `fetch_master_sheet.py` | Download a Sheet snapshot |
| `check_trail_data.py` | Validate one API major (v5 by default) from the live Sheet or a saved snapshot; used by Publish trail data |
| `build_data_status.py` | Build the password-prompted status page at `/status/`, including its Map (`status/map.js`) and read-only Sheet (`status/sheet.js`) tabs |
| `sheet_links_stale.py` | Tell Publish trail data whether the status page's Sheet tab IDs are outdated |
| `build_publishing_attempt.py` | Summarize the latest Publish trail data run for the status page |
| `validate_api_contract.py` | Validate versioned data and legacy aliases against published contracts |
| `validate_app_builds.py` | Check mobile package IDs, versions, builds and API pins against the ledger |
| `build_image_library.py` | Generate the browsable image catalog |
| `audit_trail_kml.py` | Produce geographic audit exports |

`check_hunts.py` does the same for the scavenger hunt tabs ([guide](../docs/data/scavenger-hunt.md)).

## Maintenance and historical migrations

Workbook builders, reconciliation scripts, `migrate_*`, `group_*`, `link_*`,
`rename_*`, `revise_*` and `finalize_*` are kept here beside the tooling they
support. Check their arguments and the data guide before using them; older
migration commands are not the normal publication workflow. `fixtures/` holds
committed test snapshots and must stay separate from generated `outputs/`.

## Regression checks

Install `scripts/requirements-api-contract.txt` in your Python environment first.
Browser checks additionally require Playwright, its Chromium browser, and a
local server serving `server/` on port 8765.

```sh
python3 -m unittest discover -s scripts -p 'test_*.py'
node scripts/test_image_library.mjs
```

Mobile tests belong under their platform projects.
