# Warrington Talking Trails (iOS)

This target covers Lions Pride Park and the US-202 to Bradford Dam Trail. It is
an update to the existing Lions Pride Park App Store listing
with bundle ID `org.warringtontownship.lionspride` and Warrington Township team
`ZA7MADZY65`. The current version and build are in the
[build ledger](../server/api/app-builds.json). See
[APP_STORE_RELEASE.md](APP_STORE_RELEASE.md) for the listing copy and
command-line upload workflow.

[Design board](https://miro.com/app/board/o9J_kwUBUpw=/)

[Detailed designs](https://www.figma.com/file/ONRkvP6QbuoGe6SMOUXqeA/Lions-Pride-Park-1.1?node-id=0%3A1)

[Clickable prototype](https://www.figma.com/proto/ONRkvP6QbuoGe6SMOUXqeA/Lions-Pride-Park-1.1?node-id=1%3A2&scaling=scale-down)

[App Features Spreadsheet](https://docs.google.com/spreadsheets/d/1iLrylvD0EKTV7SilVe_5p2qohvlZvPJfdiBTh6oWUz4/edit?usp=sharing)

--

[Versioned JSON Data](https://trails.warringtoneac.org/api/v5/trails.json) and
[KML routes](https://trails.warringtoneac.org/api/v5/talking-trails.kml). The
app is pinned to API contract v5 (`API_MAJOR_VERSION` in
`WarringtonTalkingTrails/Service/Utils.swift`); `base_url_string` in
`WarringtonTalkingTrails/Info.plist` supplies the host.

[Master Sheet for updating data](https://docs.google.com/spreadsheets/d/1Pl3uBhqcJbEpxifa4ko2-RpFK4rOT44P/edit);
edits publish automatically (see [publishing trail data](../docs/data/publishing.md)).

Original 2020 repositories, no longer used:
[backend data](https://github.com/chariotsolutions/lionspride-backend-data),
[Android](https://github.com/chariotsolutions/lionspride-android).
