# Master Sheet and KML data flow

For beacon registration steps, see [Register a beacon in the spreadsheet](adding-a-beacon.md).

The two editable sources have separate responsibilities:

- **Google Earth/KML owns geometry:** every Point coordinate and route shape.
- **The master spreadsheet owns content:** names, descriptions, images, beacon
  IDs and status, location configuration, trail text, turn-by-turn wording,
  tour stops and their order, and trail start/end points.

`recordKey` is the permanent join between a Beacons row, a Stop Content row and
a KML Point. Trails, Stop Content and KML route placemarks share the canonical
Trail ID. Do not move coordinates back into the spreadsheet.

The current local editor workbook, refreshed from the public Sheet on October 7
with the three missing route rows added, is:

`outputs/master/warrington-master-review.xlsx`

Overwrite this workbook for future revisions. Do not retain superseded
spreadsheet versions or their previews, inspection files, and export folders.

It contains Guide, Beacons, Locations, Trails and Stop Content tabs. Draft and
Retired rows remain in the master for ongoing planning and history but do not
enter app data.

The Guide tab stays first and includes direct links to the served KML and image
library. The external-editor workbook excludes old-source reconciliation fields
(`sourceId`, `sourceMajor`, `sourceLocationCode`, `sourceImageName`, `sourceRow`,
`decisionNotes`, `hardwareNotes`, `macAddress` and location `sourceCodes`). The
completed Decisions tab is also omitted. None of these are consumed by the
app-data generator. Join keys, KML route-group IDs, beacon placement/status and
review controls remain visible because outside editors may need them. Beacon
matching uses UUID, major and minor; the apps do not use hardware MAC addresses.

## Generation and deployment

Both v5 mobile builds download the same atomic data snapshot at
[`/api/v5/trails.json`](https://trails.warringtoneac.org/api/v5/trails.json).

The [scheduled data check](daily-data-check.md) validates changes to the Sheet.
Start **Prepare trail data release** from `main` and select **v5** to generate
a release pull request. Review and merge the pull request to publish the new
snapshot. Failed validation preserves the last successful app data.

Share [App data status](https://trails.warringtoneac.org/status/) with
Sheet editors. Opening the page downloads the current public Sheet tabs and
runs the release validator in the browser. **Check again** rereads those tabs.
After a successful check, pending changes compare that candidate with the
published app data. The page shows the latest published API and date, the
public Android and iOS versions and their API pins, and the next scheduled
Sheet check in Eastern time. **Last deployed validation** shows the report
bundled with the Pages deployment if a live check is temporarily unavailable.

Editors can also use [in-Sheet Beacons checks](../../scripts/apps-script/README.md)
for immediate reminders while editing hardware fields.

The Pages workflow reads the status page password from the
`DATA_STATUS_PASSWORD` Actions secret. The prompt hides the page in the browser.
GitHub Pages still serves the generated HTML publicly.

For v2 through v5, every KML route with a canonical `trailId` must have a matching
row in the Trails tab, and every Trails row must have a matching KML route.
Missing rows block generation and identify each omitted Trail ID in the
validation report. Routes with no beacon stops remain valid. To keep a planned
route outside app data, do not assign it an app `trailId` in KML until its
approved Trails row is ready.

The workflow defaults to **v5**. Older clients continue to use their published
versions. Content can change within a major version while field names, types
and relationships stay fixed. A
breaking contract change requires implementing a new `/api/vN/` generator,
updating both apps, and adding that version to the workflow and
`server/api/versions.json` before it can be published.

The current contract is `server/api/v5/schema.json`. Places use their
`recordKey` as `id`. Physical beacons have a `beaconMajor`, a
`beaconMinor`, and an `iBeaconUUID`, an `altBeaconUUID`, or both. v4 stores
UUIDs on Locations and supports different Majors at one location. Trails may
carry beacon-free `start` and `end` points, and any number of tour stops,
including stops without beacons. v3 supports a single Major per location.
v2 also identifies places by Minor and omits beacon-free places, trail
start/end points, and single-stop tours.

v2 through v5 use the same string
Trail ID in the Trails sheet, Stop Content sheet, and KML `trailId` metadata.
The generator canonicalizes editor capitalization and spaces to lowercase
kebab-case. Trails with no associated beacons are valid and contain route
coordinates without embedded landmark stops. The frozen v1 contract remains at
`server/api/v1/schema.json` for installed v1 clients.

For a local validation run:

```sh
python3 scripts/master_sheet.py \
  outputs/master/warrington-master-review.xlsx \
  --kml server/talking-trails.kml \
  --api-version v5 \
  --output-dir outputs/master-tour-stop-validation
```

The command writes `validation.csv`, `candidate.json` and `changes.diff` outside
the served directory. After review, `candidate.json` is the generated form of
`server/api/v5/trails.json`.

The release workflow reads public Google Sheet tabs by name with:

```sh
python3 scripts/fetch_master_sheet.py SHEET_ID /tmp/warrington-master-csv
```

Required live tab names are Beacons, Locations, Trails and Stop Content.

## Editing rules

In Google Earth/KML, keep every Point's `recordKey`. Route placemarks use the
same canonical `trailId` as the Trails tab. A route may have no beacon stops.

Each Stop Content row is one tour stop: `Trail ID`, `KML recordKey`, the
directions and `Stop Order`. Number stops 1, 2, 3 … within each trail with no
gaps; renumber whenever a stop is inserted. A place may be a stop on several
trails. Forward directions lead to the next stop and Reverse directions lead to
the previous stop. A Beacons row that has no Stop Content row is a standalone
place.

On Trails, `Start recordKey` and `End recordKey` optionally name KML Points
where the trail begins and ends. They must not be active beacons, although they
may sit beside one. A Stop Content row for a start or end leaves `Stop Order`
blank: the start row's Forward columns lead to stop 1, and the end row's Reverse
columns lead back from the end to the last stop.

On Beacons, enter the **Major**, **Minor**, and **iBeacon UUID** or
**AltBeacon UUID** broadcast by each physical beacon. Enter both UUIDs if
the device broadcasts both frame types. Major and Minor are whole numbers
from 0 to 65535. Active Minors are unique across the app. Leave all four
fields blank for a place without a physical beacon. Use a Locations ID in
`location`.

When preparing a legacy release, v4 still uses location-level UUIDs.
v2 and v3 also require one Major per location. Installed builds remain
pinned to their original API version.

To move an older Sheet whose Beacons tab still holds `trailId` and `stopOrder`
into this layout (this never publishes data):

```sh
python3 scripts/fetch_master_sheet.py SHEET_ID /tmp/warrington-master-csv
python3 scripts/migrate_tour_stops.py /tmp/warrington-master-csv /tmp/master-tour-stops.json
node scripts/build_master_workbook.mjs /tmp/master-tour-stops.json outputs/master-tour-stops
```

The migration keeps every existing column in place, appends `Stop Order` to
Stop Content and `Start recordKey`/`End recordKey` to Trails, renames the old
Beacons columns to `old trailId (unused)` and `old stopOrder (unused)`, and
prints every row that needs an editor's decision. Do not replace newer Sheet
content with an older workbook. Generation blocks if a Trail ID is unknown, a
Stop Order is missing or not consecutive, a stop is not an active Beacons row,
a Minor repeats, or a trail start/end is an active beacon.

Google Earth's web project export currently drops custom `ExtendedData`, even
though it retains each Placemark's stable `id`. Do not replace the served KML
with that download directly. Import it through the metadata-preserving command:

```sh
python3 scripts/import_google_earth_kml.py ~/Downloads/Talking\ Trails.kml
```

The importer copies names and geometry by Placemark ID, retains app join fields,
and keeps generated app points that are absent from the Earth project. It stops
if the export contains a new Placemark ID, since that item must first receive an
explicit `recordKey` or trail ID instead of being guessed from its name.

In the spreadsheet, set `reviewStatus` to Approved only when a row is ready.
Active Beacons require complete app content, a known
location, an existing image file and a matching KML Point. Minor is optional
and marks a physical beacon.

Use the public image library at `https://trails.warringtoneac.org/images/` to
browse available images and copy an image URL. Paste the full URL into the
Beacons tab's `imagePath` cell so it remains clickable in Google Sheets. The
validator accepts only HTTPS image URLs on `trails.warringtoneac.org`, confirms
that the file exists, and converts the URL back to the relative path expected by
existing app builds. Relative paths remain accepted during the transition.

Run the regression checks with:

```sh
python3 -m unittest discover -s scripts -p 'test_*.py'
```
