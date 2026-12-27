# Publishing trail data

Sheet editors do not need GitHub access. Edits to the
[master Sheet](https://docs.google.com/spreadsheets/d/1Pl3uBhqcJbEpxifa4ko2-RpFK4rOT44P/edit)
publish automatically when they pass validation.

## Flow

1. An editor changes the Sheet.
2. The [status page](https://trails.warringtoneac.org/status/) validates the live
   Sheet in the browser and lists any errors or pending changes.
3. **Publish trail data** runs every 15 minutes. If the Sheet passes and the
   data differs from what is published, it commits
   `server/api/v5/trails.json` and `server/api/v5/talking-trails.kml` to
   `main` and starts the Pages deploy.
4. Apps pinned to v5 load the new data on their next launch.

A Sheet that fails validation, including one that is mid-edit, publishes
nothing. The apps keep the last good data. That run still succeeds, so
in-progress edits do not send failure emails.

Every publish is a commit titled "Publish v5 trail data from the master Sheet"
with a link to its run. To roll back, revert that commit on `main`.

[Scavenger hunts](scavenger-hunt.md) publish in a separate job of the same workflow, to
`server/api/hunt/v1/hunts.json`. A mistake in one never blocks the other.

Only v5 is published from the Sheet. v1 to v4 are frozen: the Sheet stores
UUIDs on each beacon, which those formats cannot represent. Apps pinned to an
older version keep their last published data until users update to a v5 build.
See the [build ledger](../../server/api/app-builds.json) for each build's pin.

## GitHub Actions

| Workflow | Runs | Does |
|---|---|---|
| **Publish trail data** (`publish-trail-data.yml`) | Every 15 minutes on `main`; manual | Validates the live Sheet with `scripts/check_trail_data.py`, saves `report.json` as the **publishing-validation** artifact, commits changed data to `main`, then starts the Pages deploy. Fails only when the Sheet cannot be checked. |
| **Protect published API contracts** (`api-contract.yml`) | Pull requests that touch `server/api/`, app API pins or build settings | Rejects edits to a published `server/api/vN/schema.json`; checks a new major is registered in `versions.json` and pinned by both apps; runs `scripts/validate_app_builds.py`. |
| **Deploy server files to Pages** (`pages.yml`) | Pushes to `main`; manual; dispatched by Publish trail data | Validates every committed API snapshot and the build ledger, builds the image library and status page, then deploys `server/`. It never regenerates app data. |

Pushes made by a workflow's `GITHUB_TOKEN` do not trigger other workflows, so
Publish trail data starts the Pages deploy itself with `gh workflow run`.

## Status page

`https://trails.warringtoneac.org/status/` asks for the `DATA_STATUS_PASSWORD`
Actions secret. The prompt only hides the page; the HTML is public.

| Tile | Shows |
|---|---|
| Live validation issues | Errors in the live Sheet, with the time of the check |
| Sheet changes | **Update coming** (green; the next 15-minute run publishes it), **Up to date**, **Fix Sheet issues**, **App update needed** or **Check unavailable** |
| Last publishing run | Outcome of the latest Publish trail data run: Published, Up to date, Blocked, App update needed, Failed, Running or Cancelled |
| Published data API | The API major the Sheet publishes to |

The views are **Live validation** (errors with links to Sheet rows, and the
pending changes), **Publishing history** (the last run, its report and a link
to it), **Release details** (published API and date, and each store app's
version and API pin), **Map** and **Sheet**.

- **Map** draws every route and point from the published KML, colored by trail
  and by whether each place is in the app and has a beacon. Clicking a point
  shows its Sheet row (name, beacon, status, description, image, row link).
  Choosing a trail highlights its route, numbers its tour stops in Stop Order
  from Stop Content, adds its start and end flags, and lists the stops with
  their directions. The legend buttons show how many points of each type are
  in view and hide or show them. The **Places** table below the map lists the
  points shown (name, type, location, beacon, hardware status, trails and
  recordKey); clicking a name opens it on the map.
- **Sheet** is a read-only, searchable copy of every live Sheet tab. Row
  numbers open that row in Google Sheets.

Row links use each tab's Google Sheets ID, which the page looks up when it is
built. Re-uploading the workbook gives every tab a new ID. Each Publish trail
data run compares the live IDs with the deployed page's
(`scripts/sheet_links_stale.py`) and starts a deploy when they differ, so row
links recover within about 15 minutes of a re-upload.

**App update needed** means the Sheet holds data the current schema cannot
represent. Editors see "This change requires an app update so contact the
developer to bump the data schema version." A developer must add a new
`server/api/vN/`, update both apps and the publisher, and release new builds.

The page is rebuilt on every Pages deploy. It reads the latest run from the
GitHub API when opened, so a newer run appears before the next deploy.

## Run the check locally

Install `scripts/requirements-api-contract.txt`, then:

```sh
python3 scripts/check_trail_data.py --api-version v5 --output-dir outputs/trail-data-check
```

Add `--source` with a saved CSV directory or workbook to check that snapshot
instead of the live Sheet.
