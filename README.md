# Warrington Talking Trails

Android and iOS apps for exploring Warrington Township parks and trails, with
maps, self-guided tours, accessible landmark information and Bluetooth beacon
arrival alerts. The static website and versioned app data are hosted at
[trails.warringtoneac.org](https://trails.warringtoneac.org/).

## Find what you need

| Work | Start here |
|---|---|
| Android development, signing and Play releases | [Android guide](android/README.md) |
| Android architecture and beacon behavior | [Android architecture](android/HOW_IT_WORKS.md) |
| Android store graphics, screenshots and copy | [Play Store assets](android/PlayStoreAssets/README.md) |
| iOS development | [iOS guide](ios/README.md) |
| iOS archive, signing and App Store upload | [iOS release workflow](ios/APP_STORE_RELEASE.md) |
| iOS store graphics, metadata and screenshots | [App Store assets](ios/AppStoreAssets/README.md) |
| Edit trail content and import KML | [Master Sheet workflow](docs/data/master-sheet.md) |
| Register a beacon for a sign | [Spreadsheet guide](docs/data/adding-a-beacon.md) |
| How Sheet edits publish, the GitHub Actions and the status page | [Publishing trail data](docs/data/publishing.md) |
| Read-only data review website | [Admin preview](docs/data/admin-preview.md) |
| Website and hosting | [Server guide](server/README.md) |
| Local PDFs, workbooks, videos and audit exports | [Generated files](outputs/README.md) |
| Earlier design decisions and handoff reviews | [Historical notes](docs/history/README.md) |

## Folder layout

```text
android/                 Android source, Gradle tooling, icon masters, PlayStoreAssets/
ios/                     iOS source, Xcode project, AppStoreAssets/, CLI release workflow
server/                  Deployable website, images, KML and versioned API snapshots
scripts/                 Data import, generation, validation and regression checks
  fixtures/              Committed test inputs
docs/                    Shared workflows and historical reference
  data/                  Current Sheet/KML and admin-preview guides
  history/               Earlier reports, plans, specs and migration notes
data/                    Local source imports; not served app data
outputs/                 Local generated deliverables; one plural output directory
  guides/                Shareable PDF instructions
  videos/                Android and iOS review recordings
  master/                The single current editor workbook
  tester-tracker/        Tester tracking workbook
  kml-audit/             Geographic comparison exports
```

## Data ownership and deployment

`server/talking-trails.kml` owns point coordinates and route geometry. The
master Sheet owns text, images, beacon configuration, trail membership, stop
order and directional instructions. Join places using stable `recordKey`
values, and trails using canonical string `trailId` values. A place without
physical beacon hardware must not receive an invented Minor.

Released apps pin a major API contract under `server/api/vN/`. The current
mobile release mappings are recorded in [the build ledger](server/api/app-builds.json).
Keep older API majors and legacy URLs available for installed builds. Published
schemas are immutable; breaking changes require a new major endpoint.

The [publishing dashboard](https://trails.warringtoneac.org/status/) validates
the live Sheet. **Publish trail data** checks the Sheet every 15 minutes and
commits any passing change to `main`, so each published snapshot is in Git
history. **Protect published API contracts** checks schema changes and app
pins. **Deploy server files to Pages** serves the committed snapshot.
See [publishing trail data](docs/data/publishing.md) for the workflows and
status page, and the [data workflow](docs/data/master-sheet.md) for commands and
ownership rules.

## Validation

Run from the repository root, with `scripts/requirements-api-contract.txt`
installed in your Python environment:

```sh
python3 scripts/validate_app_builds.py
python3 scripts/validate_api_contract.py server/api/v1/schema.json server/api/v1/trails.json server/warrington-trails.json
python3 scripts/validate_api_contract.py server/api/v2/schema.json server/api/v2/trails.json
python3 scripts/validate_api_contract.py server/api/v3/schema.json server/api/v3/trails.json
python3 scripts/validate_api_contract.py server/api/v4/schema.json server/api/v4/trails.json
python3 scripts/validate_api_contract.py server/api/v5/schema.json server/api/v5/trails.json
```

See [the script index](scripts/README.md) for data tooling and tests, and the
platform guides for mobile builds. Repository-specific release and artifact
rules are in [AGENTS.md](AGENTS.md).
