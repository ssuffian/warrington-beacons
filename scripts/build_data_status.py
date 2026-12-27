"""Render the status page for the published app data."""

import argparse
from datetime import datetime
from hashlib import sha256
from html import escape
import json
import os
from pathlib import Path
from subprocess import check_output
from zoneinfo import ZoneInfo

from fetch_master_sheet import SHEET_ID, tab_gids, tab_urls
from hunts import HUNT_TABS
from master_sheet import APP_UPDATE_REQUIRED

ROOT = Path(__file__).resolve().parents[1]
APP_DATA = "server/api/v5/trails.json"
PREVIOUS_APP_DATA = "server/api/v4/trails.json"
STORE_LINKS = {
    "ios": ("iOS", "https://apps.apple.com/us/app/id1532727572", "App Store"),
    "android": ("Android", "https://play.google.com/store/apps/details?id=org.warringtontownship.talkingtrails", "Google Play"),
}
GROUPS = {"landmarks": "Places", "trails": "Trails", "locations": "Locations"}
LABELS = {
    "name": "Name",
    "location": "Location",
    "address": "Address",
    "category": "Type of place",
    "isOpen": "Open to visitors",
    "description": "Short description",
    "longDescription": "Full description",
    "trailDistanceDescription": "Trail description",
    "imagePath": "Photo",
    "imageAlt": "Photo description",
    "coordinates": "Map position",
    "beaconMinor": "Beacon Minor",
    "beaconMajor": "Beacon Major",
    "beaconMajorCode": "Beacon Major",
    "iBeaconUUID": "iBeacon UUID",
    "altBeaconUUID": "AltBeacon UUID",
}
DIRECTIONS = {
    "distanceToNextClockwise": "Forward distance",
    "distanceToNextClockwiseDescription": "Forward directions",
    "distanceToNextCounterClockwise": "Reverse distance",
    "distanceToNextCounterClockwiseDescription": "Reverse directions",
}


def load_snapshot(commit, path=APP_DATA):
    return json.loads(check_output(["git", "show", f"{commit}:{path}"], cwd=ROOT))


def record_names(snapshot):
    return {
        row["id"]: row["name"]
        for group in ("landmarks", "locations")
        for row in snapshot.get(group, [])
    }


def display_value(value):
    if value is None or value == "":
        return "Not set"
    if isinstance(value, bool):
        return "Yes" if value else "No"
    if isinstance(value, dict):
        return f'{value["latitude"]}, {value["longitude"]}'
    return str(value)


def route_positions(route):
    return [(point["latitude"], point["longitude"]) for point in route]


def changed_fields(before, after, old_names, new_names):
    fields = []
    for key, label in LABELS.items():
        old, new = before.get(key), after.get(key)
        if old != new:
            if key == "location":
                old, new = old_names.get(old, old), new_names.get(new, new)
            fields.append((label, display_value(old), display_value(new)))

    for key, label in (("start", "Trail start"), ("end", "Trail end")):
        old, new = before.get(key, {}), after.get(key, {})
        for field, suffix in (("distance", "distance"), ("directions", "directions")):
            if old.get(field) != new.get(field):
                fields.append((f"{label} {suffix}", display_value(old.get(field)), display_value(new.get(field))))
        old_point = {k: old[k] for k in ("latitude", "longitude") if k in old}
        new_point = {k: new[k] for k in ("latitude", "longitude") if k in new}
        if old_point != new_point:
            fields.append((f"{label} position", display_value(old_point or None), display_value(new_point or None)))

    old_route, new_route = before.get("boundaryCoordinates", []), after.get("boundaryCoordinates", [])
    old_stops = {point["landmarkId"]: point for point in old_route if "landmarkId" in point}
    new_stops = {point["landmarkId"]: point for point in new_route if "landmarkId" in point}
    if list(old_stops) != list(new_stops):
        fields.append((
            "Tour stops in order",
            " → ".join(old_names.get(key, key) for key in old_stops) or "No stops",
            " → ".join(new_names.get(key, key) for key in new_stops) or "No stops",
        ))
    for key in new_stops:
        if key not in old_stops:
            continue
        for field, label in DIRECTIONS.items():
            old, new = old_stops[key].get(field), new_stops[key].get(field)
            if old != new:
                fields.append((f"{new_names.get(key, key)} · {label}", display_value(old), display_value(new)))
    if route_positions(old_route) != route_positions(new_route):
        fields.append(("Route on the map", "Previous route", "Updated route"))
    return fields


def render_changes(previous, current):
    old_names = record_names(previous)
    new_names = record_names(current)
    sections = []
    for group, title in GROUPS.items():
        old = {row["id"]: row for row in previous.get(group, [])}
        new = {row["id"]: row for row in current.get(group, [])}
        cards = []
        for key in sorted(old.keys() | new.keys(), key=lambda k: ((new.get(k) or old[k])["name"].casefold(), k)):
            name = escape((new.get(key) or old[key])["name"])
            if key not in old or key not in new:
                action = "Added to the app" if key in new else "Removed from the app"
                cards.append(f"<article><h4>{name}</h4><p>{action}</p></article>")
                continue
            fields = changed_fields(old[key], new[key], old_names, new_names)
            if fields:
                rows = "".join(
                    f'<tr><th scope="row">{escape(label)}</th><td>{escape(before)}</td><td>{escape(after)}</td></tr>'
                    for label, before, after in fields
                )
                cards.append(
                    f'<article><h4>{name}</h4><table aria-label="{name}">'
                    '<thead><tr><th scope="col">Field</th><th scope="col">Before</th>'
                    f'<th scope="col">After</th></tr></thead><tbody>{rows}</tbody></table></article>'
                )
        if cards:
            sections.append(f'<details><summary>{title} ({len(cards)})</summary>{"".join(cards)}</details>')
    return "".join(sections) or "<p>No changes to show.</p>"


def display_datetime(value, *, seconds=True):
    eastern = value.astimezone(ZoneInfo("America/New_York"))
    clock = eastern.strftime("%I:%M:%S %p %Z" if seconds else "%I:%M %p %Z").lstrip("0")
    return f'<time datetime="{eastern.isoformat()}">{eastern:%B} {eastern.day}, {eastern:%Y}<span>{clock}</span></time>'


def render_public_apps(manifest):
    rows = []
    for platform, (label, url, store) in STORE_LINKS.items():
        current = manifest["currentBuilds"][platform]
        builds = [current, *(build for build in manifest["history"] if build["platform"] == platform)]
        public = next(
            (build for build in builds if build["status"] == "production" and build["appId"] == current["appId"]),
            None,
        )
        if public:
            version = f'{escape(public["version"])} ({escape(public["build"])})'
            data_api = escape(public["apiVersion"])
        else:
            version, data_api = "Unconfirmed", "—"
        rows.append(
            f'<tr><th scope="row">{label} <a href="{url}">{store}</a></th>'
            f'<td>{version}</td><td>{data_api}</td></tr>'
        )
    return f"""<section class="public-apps" aria-labelledby="public-apps-title">
      <h3 id="public-apps-title">Public app versions</h3>
      <table>
        <thead><tr><th scope="col">App</th><th scope="col">Version (build)</th><th scope="col">Data API</th></tr></thead>
        <tbody>{"".join(rows)}</tbody>
      </table>
    </section>"""


def build(password=None):
    # Read the release from the same checkout that supplies the Pages artifact.
    release, *history = check_output(
        ["git", "log", "--first-parent", "-2", "--format=%H %cI", "--", APP_DATA],
        cwd=ROOT,
        text=True,
    ).splitlines()
    commit, timestamp = release.split()
    previous = load_snapshot(history[0].split()[0]) if history else load_snapshot(commit, PREVIOUS_APP_DATA)
    updated = display_datetime(datetime.fromisoformat(timestamp.replace("Z", "+00:00")))
    current = load_snapshot(commit)
    changes = render_changes(previous, current)
    manifest = json.loads((ROOT / "server/api/app-builds.json").read_text(encoding="utf-8"))
    public_apps = render_public_apps(manifest)
    live_tabs = escape(json.dumps(tab_urls(SHEET_ID)))
    hunt_tabs = escape(json.dumps(tab_urls(SHEET_ID, HUNT_TABS)))
    api_version = Path(APP_DATA).parent.name
    brand = '<a class="brand" href="/"><img src="/site/app-icon.png" width="32" height="32" alt="">Warrington Talking Trails</a>'
    css = (ROOT / "scripts/status/status.css").read_text()
    issues_js = (ROOT / "scripts/status/issues.js").read_text()
    sheet_js = (ROOT / "scripts/status/sheet.js").read_text()
    map_js = (ROOT / "scripts/status/map.js").read_text()
    try:
        gids = tab_gids(SHEET_ID)
    except OSError:
        gids = {}  # Row links are omitted rather than pointing at a wrong tab.
    sheet_tabs = escape(json.dumps({"Guide": tab_urls(SHEET_ID)["Beacons"].replace("sheet=Beacons", "sheet=Guide"), **tab_urls(SHEET_ID),
                                    # A tab that does not exist would show another tab's rows.
                                    **tab_urls(SHEET_ID, [tab for tab in HUNT_TABS if tab in gids])}))
    prompt, hidden = "", ""
    if password:
        hidden = " hidden"
        digest = sha256(password.encode("utf-8")).hexdigest()
        prompt = f"""
  <main id="unlock" data-digest="{digest}">
    <header>{brand}</header>
    <div class="hero"><h1>App data status</h1></div>
    <form class="panel" id="unlock-form">
      <label for="status-password">Page password</label>
      <div class="unlock-controls">
        <input id="status-password" type="password" autocomplete="current-password" required>
        <button type="submit">Open status page</button>
      </div>
      <p id="unlock-error" role="status"></p>
    </form>
    <noscript><p>Enable JavaScript to open this page.</p></noscript>
  </main>"""
    return f"""<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>App data status | Warrington Talking Trails</title>
  <link rel="stylesheet" href="/status/vendor/leaflet.css">
  <script src="/status/vendor/leaflet.js" defer></script>
  <style>{css}</style>
</head>
<body>
  {prompt}
  <main id="status"{hidden}>
    <header>{brand}<a class="sheet-link" id="sheet-link" href="https://docs.google.com/spreadsheets/d/{SHEET_ID}/edit">Master Sheet ↗</a></header>
    <div class="mast"><div class="mast-copy"><h1>Publishing dashboard</h1></div></div>
    <div class="metrics" aria-label="Publishing overview">
      <div><span>Live validation issues</span><strong id="issue-count">—</strong><small id="check-time"></small></div>
      <div><span>Sheet changes</span><strong id="sheet-state">Checking</strong></div>
      <div><span>Last publishing run</span><strong id="attempt-kpi">—</strong><small id="attempt-kpi-meta"></small></div>
      <div><span>Published data API</span><strong>{api_version}</strong></div>
    </div>
    <div class="workspace">
      <nav aria-label="Dashboard views"><a href="#live-check">Live validation</a><a href="#attempt">Publishing history</a><a href="#release">Release details</a><a href="#map">Map</a><a href="#sheet">Sheet</a></nav>
      <div class="views">
      <section id="live-check" class="panel validation" data-tabs="{live_tabs}" data-hunt-tabs="{hunt_tabs}">
        <div class="card-head"><h2>Live Sheet validation</h2><button id="check-again" type="button" hidden>Check again</button></div>
        <div class="signal" role="status"><strong id="live-result">Live check unavailable</strong>
          <p id="live-description">Enable JavaScript to compare the live Sheet with {api_version}.</p></div>
        <a id="next-action" class="action" hidden></a>
        <details id="live-issues" hidden><summary></summary><ul class="issue-list" id="live-errors"></ul></details>
        <section class="published" id="pending-changes" hidden><h3>Pending changes</h3><div></div></section>
        <section class="published" id="hunt-check"><h3>Scavenger hunt</h3>
          <div role="status"><strong id="hunt-result">Checking</strong> <p id="hunt-description"></p></div>
          <details hidden><summary></summary><ul class="issue-list"></ul></details>
          <p id="hunt-warnings"></p></section>
      </section>
      <section class="panel" id="attempt" data-current-api="{api_version}"><h2>Last publishing run</h2>
        <p id="attempt-result">Publishing history unavailable.</p><div id="attempt-date" class="attempt-time"></div>
        <p id="attempt-note" hidden></p>
        <details id="attempt-issues" hidden><summary></summary><p id="attempt-description"></p><ul class="issue-list"></ul></details>
        <a id="run-link" href="https://github.com/ssuffian/warrington-beacons/actions/workflows/publish-trail-data.yml">View publishing runs ↗</a>
      </section>
    <section class="panel release" id="release"><div><h2>Published data</h2>
      <dl class="release-row"><div><dt>Data API</dt><dd><a class="api" href="/api/{api_version}/trails.json">{api_version}</a></dd></div>
      <div><dt>Published</dt><dd>{updated}</dd></div></dl></div>{public_apps}
      <details class="history published"><summary>Latest published changes</summary>{changes}</details>
    </section>
      <section class="panel" id="map">
        <div class="card-head"><h2>Trail map</h2><button id="map-refresh" type="button">Refresh</button></div>
        <p class="sheet-note">Routes and point positions come from the published KML. Names, beacons and tour stops come from the live Sheet.</p>
        <div class="sheet-controls"><select id="map-trail" aria-label="Trail to show"><option value="">All trails and places</option></select></div>
        <p id="map-status" role="status"></p>
        <div class="map-layout"><div id="trail-map" aria-label="Trail map"></div>
          <aside id="map-stops-panel" hidden><h3>Tour stops</h3><p id="map-trail-note"></p><ol id="map-stops"></ol></aside></div>
        <div class="map-legend" id="map-legend" aria-label="Show or hide point types"></div>
        <h3 class="map-table-title">Places</h3>
        <div class="sheet-scroll"><table id="map-table"><thead></thead><tbody></tbody></table></div>
        <p id="map-table-empty" class="sheet-note" hidden>No points match. Turn a point type back on in the legend.</p>
      </section>
      <section class="panel" id="sheet" data-tabs="{sheet_tabs}">
        <div class="card-head"><h2>Master Sheet</h2><button id="sheet-refresh" type="button">Refresh</button></div>
        <p class="sheet-note">A read-only copy of the live Sheet. Row numbers open that row in Google Sheets for editing.</p>
        <div class="sheet-controls"><div id="sheet-tabs" class="sheet-tabs" aria-label="Sheet tabs"></div>
          <input id="sheet-search" type="search" placeholder="Search this tab" aria-label="Search this tab"></div>
        <p id="sheet-status" role="status"></p>
        <div class="sheet-scroll" tabindex="0" aria-label="Sheet rows"><table id="sheet-table"><thead></thead><tbody></tbody></table></div>
      </section>
      </div>
    </div>
  </main>
  <script type="module">
    const APP_UPDATE_REQUIRED = {json.dumps(APP_UPDATE_REQUIRED)};
    const sheetTabs = {json.dumps(gids)};
    {issues_js}
    {sheet_js}
    {map_js}
    async function sha256Hex(bytes) {{
      const hash = await crypto.subtle.digest("SHA-256", bytes);
      return Array.from(new Uint8Array(hash), byte => byte.toString(16).padStart(2, "0")).join("");
    }}
    const unlock = document.querySelector("#unlock");
    if (unlock) {{
      const digest = unlock.dataset.digest;
      const storageKey = "warrington-data-status";
      let saved;
      try {{ saved = sessionStorage.getItem(storageKey); }} catch {{}}
      if (saved !== digest) {{
        const form = document.querySelector("#unlock-form");
        const field = document.querySelector("#status-password");
        const feedback = document.querySelector("#unlock-error");
        await new Promise(resolve => {{
          form.addEventListener("submit", async event => {{
            event.preventDefault();
            try {{
              if (await sha256Hex(new TextEncoder().encode(field.value)) !== digest) {{
                feedback.textContent = "Incorrect password. Try again.";
                field.select();
                return;
              }}
              try {{ sessionStorage.setItem(storageKey, digest); }} catch {{}}
              field.value = "";
              resolve();
            }} catch {{
              feedback.textContent = "Could not check the password. Open this page over HTTPS.";
            }}
          }});
        }});
      }}
      unlock.hidden = true;
      const status = document.querySelector("#status");
      status.hidden = false;
      if (saved !== digest) {{
        const heading = status.querySelector("h1");
        heading.tabIndex = -1;
        heading.focus();
      }}
    }}
    const navigation = document.querySelector("nav[aria-label='Dashboard views']");
    const views = Array.from(navigation.querySelectorAll("a"));
    function selectView() {{
      const selected = views.find(link => link.hash === location.hash) || views[0];
      for (const link of views) {{
        const active = link === selected;
        document.querySelector(link.hash).hidden = !active;
        if (active) link.setAttribute("aria-current", "page");
        else link.removeAttribute("aria-current");
      }}
      if (selected.hash === "#sheet") ensureSheetLoaded();
      if (selected.hash === "#map") ensureMapLoaded().then(() => mapView.map?.invalidateSize());
    }}
    navigation.addEventListener("click", event => {{
      const link = event.target.closest("a");
      if (!link || event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return;
      event.preventDefault();
      if (location.hash !== link.hash) history.pushState(null, "", link.hash);
      selectView();
    }});
    document.querySelector("#sheet-refresh").addEventListener("click", loadSheet);
    document.querySelector("#map-refresh").addEventListener("click", () => mapView.map ? loadSheet() : ensureMapLoaded());
    document.querySelector("#sheet-search").addEventListener("input", () => {{ if (sheetView.loadedAt) renderSheet(); }});
    window.addEventListener("hashchange", selectView);
    window.addEventListener("popstate", selectView);
    selectView();
    const live = document.querySelector("#live-check");
    const result = document.querySelector("#live-result");
    const errors = document.querySelector("#live-errors");
    const retry = document.querySelector("#check-again");
    const pending = document.querySelector("#pending-changes");

    const description = document.querySelector("#live-description");
    const disclosure = document.querySelector("#live-issues");
    const stamp = document.querySelector("#check-time");
    const sheetState = document.querySelector("#sheet-state");
    async function checkLiveSheet() {{
      retry.disabled = true;
      sheetState.textContent = "Checking";
      const count = document.querySelector("#issue-count");
      const action = document.querySelector("#next-action");
      count.textContent = "—";
      action.hidden = true;
      action.onclick = null;
      pending.hidden = true;
      errors.replaceChildren();
      disclosure.hidden = true;
      disclosure.open = false;
      description.textContent = "Comparing the current Sheet with published {api_version} data.";
      stamp.textContent = "";
      live.classList.remove("clear", "blocked");
      result.textContent = "Checking the live Sheet…";
      try {{
        const worker = new Worker("./check-worker.js");
        const report = await new Promise((resolve, reject) => {{
          const timeout = setTimeout(() => {{
            worker.terminate();
            reject(new Error("Live check timed out"));
          }}, 60000);
          const finish = callback => value => {{
            clearTimeout(timeout);
            worker.terminate();
            callback(value);
          }};
          worker.onmessage = finish(event => resolve(event.data));
          worker.onerror = finish(reject);
          worker.postMessage({{ tabs: JSON.parse(live.dataset.tabs), huntTabs: JSON.parse(live.dataset.huntTabs) }});
        }});
        if (report.unavailable) throw new Error("Live check unavailable");
        showHunts(report.hunts);
        const checked = new Date().toLocaleTimeString([], {{ hour: "numeric", minute: "2-digit" }});
        count.textContent = String(report.errors.length);
        stamp.textContent = `Checked at ${{checked}}`;
        if (report.errors.length) {{
          live.classList.add("blocked");
          result.textContent = "Publication blocked";
          showIssues(report.errors, errors, disclosure, disclosure.querySelector("summary"), description, report.summary);
          sheetState.textContent = report.appUpdateRequired ? "App update needed" : "Fix Sheet issues";
          if (report.appUpdateRequired) {{
            result.textContent = "App update required";
            description.textContent = APP_UPDATE_REQUIRED;
            action.href = "#live-issues";
            action.textContent = "View contract issues";
            action.onclick = event => {{
              event.preventDefault();
              disclosure.open = true;
              disclosure.querySelector("summary").focus();
            }};
          }} else {{
            const sheetIssue = report.errors.find(error => /^(Beacons|Locations|Trails|Stop Content) rows? /.test(error.source));
            action.href = sheetIssue ? sheetRow(sheetIssue.source) : document.querySelector("#run-link").href;
            action.textContent = sheetIssue ? "Open affected Sheet row ↗" : "Inspect publishing workflow ↗";
            if (sheetIssue) description.textContent = sheetIssue.source + " · " + sheetIssue.message;
          }}
          action.hidden = false;
        }} else {{
          live.classList.add("clear");
          sheetState.textContent = report.changed ? "Awaiting publication" : "Published";
          result.textContent = report.changed ? "Validation passed" : "Published data is up to date";
          description.textContent = report.changed
            ? "These changes publish automatically within about 15 minutes."
            : "The live Sheet matches the published release.";
          if (report.changed) {{
            // The release diff renderer escapes each Sheet value before producing HTML.
            pending.querySelector("div").innerHTML = report.changes;
            pending.hidden = false;
          }}
        }}
      }} catch {{
        showHunts({{ status: "UNAVAILABLE", errors: [], warnings: [] }});
        sheetState.textContent = "Check unavailable";
        result.textContent = "Live check unavailable";
        description.textContent = "Check again to retry the live Sheet validation.";
        action.href = "#attempt";
        action.textContent = "View publishing history";
        action.hidden = false;
      }} finally {{
        retry.disabled = false;
      }}
    }}
    retry.hidden = false;
    retry.addEventListener("click", () => {{
      checkLiveSheet();
      loadPublishingAttempt();
    }});
    checkLiveSheet();

    loadPublishingAttempt();
  </script>
</body>
</html>
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(build(os.environ.get("DATA_STATUS_PASSWORD")), encoding="utf-8")


if __name__ == "__main__":
    main()
