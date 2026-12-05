# Local source imports

`imports/talking-trails-google-earth.kml` is a retained local import, not the geographic source
served to apps. Do not copy it over the served KML directly.

The canonical geographic source is `server/talking-trails.kml`. Import Google
Earth exports with `scripts/import_google_earth_kml.py` to preserve stable joins
and metadata. Follow the [master-sheet workflow](../docs/data/master-sheet.md).
Generated audits and editor workbooks belong under `outputs/`.
