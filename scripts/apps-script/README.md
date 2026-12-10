# Beacon checks in Google Sheets

Bind [Code.gs](Code.gs) to the master Sheet to show a toast with the row and
problem when an editor changes a Beacons row. Editors can use **Trail data →
Check beacon rows** to review the tab. The checks cover record keys, duplicate
active Minors, Major and Minor ranges, and UUIDs when the per-beacon UUID
columns are present.

To install it, open the master Sheet as an editor and choose **Extensions →
Apps Script**. Add the code to the bound project and save. If the project
already defines `onOpen` or `onEdit`, preserve the existing handlers and add
the corresponding calls to them. Reopen the Sheet to load the menu. An edit
in the sheet runs the simple trigger automatically.

The toast is a quick editing check. Open [App data status](https://trails.warringtoneac.org/status/)
for the full live Sheet, KML, image, and API contract checks.
