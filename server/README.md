# Warrington Trails data server

Static JSON served at `https://trails.warringtoneac.org/`. The hosting provider
may change, but releases always deploy committed files from `server/`.

## Versioned API

Mobile releases pin a major API version in the URL. A major version changes only
when the JSON or KML contract has a breaking change.

| Version | Status | JSON | KML | Trail identifier |
| --- | --- | --- | --- | --- |
| v1 | Legacy production | `/api/v1/trails.json` | `/api/v1/talking-trails.kml` | Numeric trail ID plus KML `trailGroupId` |
| v2 | Supported (frozen) | `/api/v2/trails.json` | `/api/v2/talking-trails.kml` | Unified string Trail ID; route-only trails allowed |
| v3 | Supported (frozen) | `/api/v3/trails.json` | `/api/v3/talking-trails.kml` | Places keyed by recordKey with optional `beaconMinor`; stops without beacons; trail start/end points |
| v4 | Supported (frozen) | `/api/v4/trails.json` | `/api/v4/talking-trails.kml` | v3 places and trails, with Major and Minor stored together on each active beacon |
| v5 | Current | `/api/v5/trails.json` | `/api/v5/talking-trails.kml` | v4 with `iBeaconUUID`/`altBeaconUUID` on each beacon |

Only v5 is published from the master Sheet. v1 to v4 cannot represent
per-beacon UUIDs, so their snapshots no longer change.

Each published version has a machine-readable JSON Schema at
`/api/vN/schema.json`. **Publish trail data** validates the v5 candidate against
its schema before committing it. The Pages deploy validates every committed
snapshot, and the v1 legacy alias, against its schema.

Changing values, wording, coordinates, images, beacon assignments, or adding and
removing records does not require a version bump when the resulting document
still satisfies the current schema and its cross-record invariants. Changing a
field name or type, adding or removing a field, changing a required field,
changing an allowed enum value, or changing how records relate requires a new
major API version and corresponding app support. `additionalProperties: false`
makes accidental fields fail validation instead of silently expanding v1.
GitHub also treats every schema already present on `main` as immutable: a new
major version is added in a new directory instead of editing the old schema.

Scavenger hunts have their own contract at `/api/hunt/v1/hunts.json` and are not listed in
`versions.json`. `/hunt/t/` is the page an NFC dot opens when the app is not installed, and
`/.well-known/apple-app-site-association` lets iPhones open dots in the app.

`/api/versions.json` lists only versions that have actually been published.

Its `currentVersion` also drives an **Update available** alert. At launch, app
builds from 2026-12 onward compare it with the API version they are pinned to.
If `currentVersion` is newer, the app asks the visitor to update and links to
its store listing, once for each new version. Raise `currentVersion` only after
the builds that read the new version are live in both stores. Builds released
before this feature never show the alert.

`/api/app-builds.json` is the release ledger for mobile clients. Its
`currentBuilds` entries record each platform's store version, build number,
application ID, pinned API version and exact data URLs. Move the former entry to
`history` and add the new current entry whenever a mobile build number changes.
The status is a short operational note such as `readyForUpload`,
`appStoreProcessing`, `testFlight`, `playTesting` or `production`; update it as
the build advances through the stores. The ledger is available publicly at
`https://trails.warringtoneac.org/api/app-builds.json`.

Run `python3 scripts/validate_app_builds.py` before a release. It reads the
Android and iOS build settings and API constants directly, verifies that their
API version is published, and fails if the ledger or endpoint URLs disagree.
The same check runs in GitHub Actions and before Pages deployment. This ledger
tracks which API a build was made to use. App Store Connect and Play Console
remain the sources for install/adoption counts on users' phones.

Content and trail status may change within a major version. Field names, field
types and relationships may not. Never point a released app at `latest`; pin it
to `/api/vN/` so a future schema migration cannot silently break installed
builds.

The legacy `/warrington-trails.json` and complete `/api/v1/` snapshot remain
available for existing app builds. The unversioned `/talking-trails.kml` is the
editable source for current releases. Sheet edits reach the JSON endpoint only
through **Publish trail data**, and a failed validation publishes nothing.

## Image library

`https://trails.warringtoneac.org/images/` is a searchable library of every
JPG, PNG, WebP and GIF under each location's `images` directory. Its cards open
the full image and copy the absolute URL used in the master Sheet. Rebuild it
with `python3 scripts/build_image_library.py`; the Pages workflow runs that
command on every deploy so landmark usage stays current.

The master Sheet may store either an existing relative image path or the full
`https://trails.warringtoneac.org/...` URL. Full URLs are preferred because
Google Sheets makes them clickable. The JSON generator validates the hosted
file and emits a relative path so already-installed app builds remain compatible.

## Status page

`/status/` is generated on each Pages deploy by `scripts/build_data_status.py`.
It validates the live Sheet, shows publishing runs and releases, and has a
trail **Map** (KML routes and points with live Sheet details; Leaflet is vendored
in `status/vendor/`) and a read-only **Sheet** tab. See [publishing trail data](../docs/data/publishing.md#status-page).

## Google Earth route geometry

`talking-trails.kml` is the current served route source imported from the
September 29, 2026 Talking Trails Google Earth project. After deployment it is
available at `https://trails.warringtoneac.org/talking-trails.kml`.

Both apps' overview maps fetch this file and draw its LineStrings and Polygon
boundaries. KML owns all route geometry and Point coordinates. The Sheet's Stop
Content tab owns tour membership and order; `trailId` and `stopOrder` on Point
placemarks are legacy metadata and are not used. Multiple geometries with the same route group remain separate in
KML; the generator combines them for the selected tour's JSON route.

Route placemarks are grouped into Lions Pride Park, US-202 and Trails Needing
Location Review folders. Each route has `location`, legacy `trailGroupId`, and
the v2 unified `trailId` ExtendedData. Repeated Kids Mt. geometries share one
trail ID; the three named Mill Creek routes have distinct trail IDs.

Point placemarks store the master workbook's stable `recordKey` in
ExtendedData. Use Google Earth/KML to edit point locations and route geometry.
Use the workbook for text, hardware status, app inclusion, beacon
configuration, tour stops, stop order and directional wording.

`scripts/master_sheet.py` validates the workbook and KML together and generates
the atomic versioned trail data consumed by both apps.
**Publish trail data** validates the public Sheet tabs every 15 minutes and
commits any passing change to `main`, then deploys it. See
[publishing trail data](../docs/data/publishing.md).

Update the served copy here for future deployments. `data/imports/talking-trails-google-earth.kml`
is the original import snapshot, not the active served source. Neither copying
the file nor changing app source publishes a deployment or updates installed
apps; a data publish and new app builds are required.

Legacy files kept for older installed builds (not updated):

- `warrington-trails.json` — v1 alias, identical to `/api/v1/trails.json`
- `us-202/us202trail-v2.json` — US-202 park file used by early iOS builds
- `lions-pride-park/lionsPrideData.json` — Lions Pride park file used by early iOS builds

## Beacon identifiers

Physical beacons **dual-advertise iBeacon and AltBeacon frames**, and the two
frames do not necessarily carry the same UUID (Lions Pride hardware uses
`035a0617-0875-4cc7-a29c-be0caa8f557c` for iBeacon and
`00112233-4455-6677-8899-aabbccddeeff` for AltBeacon). Both frames carry the
same Major and Minor. Minors are unique across the app; Majors may differ within
a park.

From v5, each beacon's identifiers live on its Beacons row in the master Sheet
and on its landmark in `/api/v5/trails.json` as `iBeaconUUID`, `altBeaconUUID`,
`beaconMajor` and `beaconMinor`. iOS ranges only iBeacon frames (CoreLocation
limitation), so it uses `iBeaconUUID`; Android ranges both UUIDs so a beacon is
seen on whichever frame its hardware broadcasts. List the current values with:

```sh
python3 -c "import json; [print(l['location'], l.get('beaconMajor'), l['beaconMinor'], l['name'], l.get('iBeaconUUID'), l.get('altBeaconUUID')) for l in json.load(open('server/api/v5/trails.json'))['landmarks'] if 'beaconMinor' in l]"
```

### Testing with these values

Both apps match a detection to the place whose `beaconMajor` and `beaconMinor`
both match. A Major does not identify a location.

- **Android (debug builds):** `android/simulate_beacon.sh 17/1016` fakes a
  detection without radio hardware; watch real scans with
  `adb logcat -s BeaconScanner` (`Region park-beacons-<uuid>-<major>-<minor>: N ranged` lines).
- **iOS (debug builds):** `ios/simulate_beacon.sh 17/1016`, or
  `xcrun simctl openurl booted "warringtontalkingtrails://fakebeacon?major=17&minor=1016&distance=2.5"`.
- **Field check:** a BLE scanner app (e.g. nRF Connect) at the park should show
  both advertisement frames with the UUIDs, Major and Minor on the beacon's row;
  absence means dead hardware, not an app bug. If a beacon shows in the scanner
  app but never triggers ours, compare the UUID on **each frame** against the
  beacon's row — a frame carrying an unexpected UUID means the app is filtering
  it out at the region match.
