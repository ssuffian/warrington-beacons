# Repository instructions

## Folder organization

Use the root README as the current navigation index. Keep native application
source and build tooling in `android/` and `ios/`; keep deployable website and
API paths in `server/`. Do not reorganize native project internals or served
URLs as part of a housekeeping task.

Use only `outputs/` (plural) for local generated deliverables: `guides/` for
PDFs, `videos/` for both platforms' review recordings, `master/` for the current
editor workbook, and descriptive folders for audits and trackers. Do not create
`output/` or place generated deliverables at the repository root. This repo's
output convention takes precedence over generic artifact-skill output paths.
Keep platform store assets in `android/PlayStoreAssets/` and
`ios/AppStoreAssets/`. Mobile release binaries retain the paths below.

Current shared data instructions live in `docs/data/`. Keep earlier reports,
plans, specs and reconciliation notes under `docs/history/`, clearly marked as
historical. Source imports under `data/` are not served geographic truth.
When moving files, update links, commands, ignore rules and indexes together.
Preserve unrelated work during a reorganization.


## iOS TestFlight releases

The iOS app updates the existing Lions Pride Park App Store record, not a new
listing. Keep bundle ID `org.warringtontownship.lionspride`, Apple team
`ZA7MADZY65`, and App Store ID `1532727572`. Do not upload the combined app under
the earlier personal-team identifier `org.warringtoneac.talkingtrails`.

Use the documented command-line release workflow in `ios/APP_STORE_RELEASE.md`.
This Apple team uses Xcode's automatic App Store signing during
`xcodebuild -exportArchive`; a local `Apple Distribution` keychain identity is
not required.

Use command-line tools and local signing data for build, signing, upload, and
verification work. Do not open Xcode or a web browser unless the user explicitly
asks for interactive work in one of those applications.

Create an unsigned Release archive with `CODE_SIGNING_ALLOWED=NO`, then export
or upload it with `-allowProvisioningUpdates` and the appropriate plist in
`ios/`. Do not first attempt a normally signed archive, open Xcode, ask the user
to create a distribution certificate, or infer that signing assets disappeared
because `security find-identity` has no `Apple Distribution` entry. That path
selects development signing and can fail with the misleading “team has no
devices” error.

Before uploading, increment `CURRENT_PROJECT_VERSION` in both app target build
configurations, verify the archive's `CFBundleVersion`, and run the relevant
build/tests. Uploading is an external release action; only perform it when the
user requested the TestFlight upload.

Every mobile build must have a matching entry in
`server/api/app-builds.json`. When an Android version code/name or iOS build or
marketing version changes, move the old entry to `history`, update
`currentBuilds`, and run `python3 scripts/validate_app_builds.py`. When an API
pin changes, update this ledger in the same commit. Both apps must continue to
show their app version, build number and data API version in Settings. Update
the current build's ledger status as it advances through the stores, using
`readyForUpload`, `appStoreProcessing`, `testFlight`, `playTesting` or
`production` as appropriate.

Keep deployable mobile artifacts in their established locations. Store only the
current signed iOS IPA in `ios/AppStoreAssets/Build/`, replacing older local IPA
exports. Keep the current Android AAB only at
`android/app/build/outputs/bundle/release/app-release.aab`; remove Gradle's
intermediary AAB after verification. Do not create a second release-artifact
tree under `outputs/`.

## Master data and map releases

Keep only the current local editor spreadsheet at
`outputs/master/warrington-master-review.xlsx`. Overwrite it for future
revisions. Remove superseded spreadsheet versions and their associated previews,
inspection files, export folders and spreadsheet-only review artifacts.

Treat `server/talking-trails.kml` as the sole source of geographic truth for
point coordinates and route shapes. The Stop Content tab owns tour membership
(`Trail ID`) and tour sequence (`Stop Order`); the Trails tab names each trail's
optional beacon-free Start and End points. Google Earth web cannot reliably
maintain that metadata. Do not use KML Point membership fields during generation;
old Point values remain migration/history metadata only.

Treat the master Sheet as the source of text, images, beacon IDs/status,
location configuration, trail membership, stop order and directional instructions. Join a Sheet row to a KML
Point only with the stable `recordKey`. From v2, join Trails, Stop Content and
route placemarks with the same canonical string `trailId`. A Beacons row is a
place; a blank Minor means it has no physical beacon. Never assign a made-up
Minor to a place without hardware.
`kmlTrailGroupId`/`trailGroupId` remains v1 metadata only. Do not guess a link
from name or proximity.

Do not make either mobile app download live Sheet tabs independently. Generate
and validate the single atomic `server/api/v5/trails.json` with
`scripts/master_sheet.py` (through `scripts/check_trail_data.py`); both current
apps consume that file. `server/warrington-trails.json` is the frozen v1 legacy
alias. A validation failure must stop the app-data update and preserve the last
successful app data. Static website assets may still deploy with that preserved
data.

Pin released apps to a major data contract under `server/api/vN/`. Keep v1 and
the unversioned legacy URLs available for installed builds. v2 uses one
canonical string Trail ID across the Sheet, KML, JSON, and new clients, and it
allows routes without beacon stops. v3 identifies places by `recordKey`, adds an
optional `beaconMinor`, and adds optional trail `start`/`end` points. v4 stores
Major and Minor together per beacon and allows mixed Majors at a location. v5
adds `iBeaconUUID`/`altBeaconUUID` to each beacon. Only v5 is published from the
Sheet; v1 to v4 cannot represent per-beacon UUIDs and stay frozen at their last
snapshot. Never repoint a released app to a moving
`latest` endpoint, and never overwrite an older major version with a breaking
schema.

Sheet editors do not have GitHub access, so Sheet edits publish
automatically. **Publish trail data** runs every 15 minutes (or manually). It
validates the live Sheet for the current API major (v5). A passing snapshot that
differs from the published data is committed directly to `main`, so every
published version stays in Git history for rollback, and the workflow then
starts the Pages deploy. A failing Sheet, including one that is mid-edit,
publishes nothing and keeps the last good data; that run still succeeds and
records the report for the dashboard. The publishing dashboard shows editors
the live validation result and pending changes. Site deploys serve only the
committed data and must never regenerate app JSON themselves.
Scavenger hunts (`Badges`, `Hunt Items` and `Hunt Dots` tabs) publish in their own
job of the same workflow to `server/api/hunt/v1/`, so neither blocks the other.
That schema is immutable like the trail schemas. See `docs/data/scavenger-hunt.md`.
Hunt names, photos, progress and badges must never leave the phone or enter backups.
Keep only three workflows for this flow: Publish trail data, Protect published
API contracts (schema immutability and app pins), and Deploy server files to
Pages. Add a new major version (and point the publisher at it) only after its
generator, fixtures, both apps and `server/api/versions.json` are ready.

Treat `server/api/vN/schema.json` and its documented cross-record invariants as
the immutable contract for a published major version. Data-only changes may add,
remove or revise records when they still validate. Do not edit an existing
schema to admit a field, type, required-property, enum or relationship change;
create a new major endpoint and update both apps instead. Run
`scripts/validate_api_contract.py` for versioned JSON and legacy aliases before
deployment.
The **Protect published API contracts** workflow rejects edits or deletion of a
schema already present on `main`; add a new `server/api/vN/schema.json` instead.

Use full `https://trails.warringtoneac.org/...` URLs in the Sheet's `imagePath`
cells so editors can open them directly. `scripts/master_sheet.py` must normalize
those URLs to server-relative paths in app JSON to preserve compatibility with
installed builds. Generate the browsable `/images/` catalog with
`scripts/build_image_library.py`; do not hand-maintain its cards.

Keep the served KML link on the first Guide tab of any master workbook intended
for outside editors. Exclude old-source reconciliation columns and the completed
Decisions tab from that editor workbook, but retain `recordKey`,
`kmlTrailGroupId`, beacon placement/status fields and review controls because
they support the KML join and field maintenance. Exclude `macAddress`; neither
mobile app nor the JSON generator uses it.

Use the command-line workflows documented in `docs/data/master-sheet.md`. Do not open
Xcode or Google Earth merely to inspect or build files; use them only when the
user explicitly wants interactive editing in those apps.

Never copy a Google Earth web-project export directly over the served KML;
Earth drops the app's `ExtendedData`. Import downloads with
`scripts/import_google_earth_kml.py` so stable Placemark IDs preserve join and
tour metadata as well as generated points that are not stored in Earth.
