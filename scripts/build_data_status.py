"""Render the public status page for the committed v4 app data."""

import argparse
from datetime import datetime, timedelta, timezone
from hashlib import sha256
from html import escape
import json
import os
from pathlib import Path
import re
from subprocess import check_output
from zoneinfo import ZoneInfo

from fetch_master_sheet import SHEET_ID, tab_urls
from sheet_checkpoint import checkpoint

ROOT = Path(__file__).resolve().parents[1]
APP_DATA = "server/api/v4/trails.json"
PREVIOUS_APP_DATA = "server/api/v3/trails.json"
STORE_LINKS = {
    "ios": ("iOS", "https://apps.apple.com/us/app/id1532727572", "App Store"),
    "android": ("Android", "https://play.google.com/store/apps/details?id=org.warringtontownship.talkingtrails", "Google Play"),
}
SHEET_CHECK_WORKFLOW = ROOT / ".github/workflows/check-trail-data.yml"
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


def previous_major_snapshot(commit):
    snapshot = load_snapshot(commit, PREVIOUS_APP_DATA)
    majors = {row["id"]: row.pop("beaconMajorCode") for row in snapshot["locations"]}
    for row in snapshot["landmarks"]:
        if "beaconMinor" in row:
            row["beaconMajor"] = majors[row["location"]]
    return snapshot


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
            sections.append(f'<section><h3>{title}</h3>{"".join(cards)}</section>')
    return "".join(sections) or "<p>No changes to show.</p>"


def display_datetime(value):
    eastern = value.astimezone(ZoneInfo("America/New_York"))
    clock = eastern.strftime("%I:%M:%S %p %Z").lstrip("0")
    return f'<time datetime="{eastern.isoformat()}">{eastern:%B} {eastern.day}, {eastern:%Y}<span>{clock}</span></time>'


def render_next_check(now):
    schedule = re.search(r"""(?m)^\s*- cron: ['"]([0-9,]+) (\*|\d{1,2}) \* \* \*['"]""",
                         SHEET_CHECK_WORKFLOW.read_text(encoding="utf-8"))
    if schedule is None:
        return ""
    minutes, hour = schedule.groups()
    hours = range(24) if hour == "*" else (int(hour),)
    slots = sorted(h * 60 + int(m) for h in hours for m in minutes.split(","))
    midnight = now.replace(hour=0, minute=0, second=0, microsecond=0)
    elapsed = (now - midnight).total_seconds() / 60
    next_slot = next((slot for slot in slots if slot > elapsed), slots[0] + 1440)
    return display_datetime(midnight + timedelta(minutes=next_slot)).replace(
        "<time ", f'<time id="next-sheet-check" data-slots="{",".join(map(str, slots))}" ', 1
    )


def editor_issue(item, names):
    issue, source = item["issue"], item["source"]
    duplicate = re.fullmatch(r"Locations contains more than one row for (.+) \([^()]+\)\.", issue)
    if duplicate:
        return f'Duplicate location for {duplicate[1]}', "Keep one Locations row for this park.", source
    conflict = re.fullmatch(
        r"v[23] requires one Major per location\. (\S+) has Major (\d+) on \S+ and (\d+) on (\S+)\.", issue
    )
    if conflict:
        location, shared, assigned, key = conflict.groups()
        name = names.get(key, key)
        place = names.get(location, location)
        return (
            f'{name} has a different beacon Major',
            f'The Sheet lists {assigned} for {name}. Another active beacon at {place} uses {shared}.',
            source,
        )
    return issue, "", source or (item["record"] if item["stage"] == "Sheet/KML" else "App data")


def render_validation(report, names):
    if report is None:
        return '<section class="validation"><h2>Sheet check unavailable</h2></section>'

    if report["status"] == "PASSED":
        headings = {True: "App data is up to date", False: "Sheet changes are ready to publish"}
        heading = headings.get(report.get("matchesPublished"), "Sheet passed validation")
        return f'<section class="validation clear"><h2>{heading}</h2></section>'

    problems = {}
    for item in report["problems"]:
        if item["stage"] in ("Input/runtime", "Generator"):
            problems[("The Sheet or map data could not be checked.", "", "")] = None
            continue
        problems[editor_issue(item, names)] = None
    issues = "".join(
        f'<li><strong>{escape(title)}</strong>'
        f'{f"<p>{escape(detail)}</p>" if detail else ""}'
        f'{f"<small>{escape(label)}</small>" if label else ""}</li>'
        for title, detail, label in problems
    )
    unavailable = all(item["stage"] in ("Input/runtime", "Generator") for item in report["problems"])
    heading = "Sheet check unavailable" if unavailable else "Update blocked"
    return f'<section class="validation blocked"><h2>{heading}</h2><ul>{issues}</ul></section>'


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
      <h2 id="public-apps-title">Public app versions</h2>
      <table>
        <thead><tr><th scope="col">App</th><th scope="col">Version (build)</th><th scope="col">Data API</th></tr></thead>
        <tbody>{"".join(rows)}</tbody>
      </table>
    </section>"""


def build(report=None, password=None):
    # Read the release from the same checkout that supplies the Pages artifact.
    release, *history = check_output(
        ["git", "log", "--first-parent", "-2", "--format=%H %cI", "--", APP_DATA],
        cwd=ROOT,
        text=True,
    ).splitlines()
    commit, timestamp = release.split()
    previous = load_snapshot(history[0].split()[0]) if history else previous_major_snapshot(commit)
    updated = display_datetime(datetime.fromisoformat(timestamp))
    current = load_snapshot(commit)
    changes = render_changes(previous, current)
    manifest = json.loads((ROOT / "server/api/app-builds.json").read_text(encoding="utf-8"))
    public_apps = render_public_apps(manifest)
    live_tabs = escape(json.dumps(tab_urls(SHEET_ID)))
    api_version = Path(APP_DATA).parent.name
    validation = render_validation(report, record_names(current))
    checked = display_datetime(datetime.fromisoformat(report["checkedAt"])) if report else "Unavailable"
    next_check = render_next_check(datetime.now(timezone.utc))
    schedule = f'<div><dt>Next scheduled publishing check</dt><dd>{next_check}</dd></div>' if next_check else ""
    prompt, hidden = "", ""
    if password:
        hidden = " hidden"
        digest = sha256(password.encode("utf-8")).hexdigest()
        prompt = f"""
  <main id="unlock" data-digest="{digest}">
    <header><p>Warrington Talking Trails</p></header>
    <h1>App data status</h1>
    <form id="unlock-form">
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
  <style>
    :root {{
      color-scheme: light; color: #202924; background: #fbfbf7;
      font: 1rem/1.5 system-ui, sans-serif; --muted: #536258; --rule: #d4dbd2; --green: #254d37;
    }}
    body {{ margin: 0; border-top: 4px solid var(--green); }}
    main {{ max-width: 45rem; margin: 0 auto; padding: 0 1.25rem 3rem; }}
    header {{ display: flex; flex-wrap: wrap; align-items: baseline; justify-content: space-between; gap: .35rem 1rem;
      padding: .85rem 0; border-bottom: 1px solid var(--rule); font-size: .85rem; }}
    header p {{ margin: 0; color: var(--muted); }}
    header a {{ color: var(--green); font-weight: 650; text-underline-offset: .2em; }}
    #unlock {{ max-width: 31rem; }}
    #unlock label {{ display: block; margin-bottom: .35rem; font-size: .9rem; font-weight: 650; }}
    .unlock-controls {{ display: flex; flex-wrap: wrap; gap: .55rem; }}
    .unlock-controls input, .unlock-controls button {{ min-height: 2.65rem; font: inherit; padding: .4rem .65rem; border-radius: .22rem; }}
    .unlock-controls input {{ flex: 1 1 12rem; min-width: 0; border: 1px solid #7a887d; background: white; color: inherit; }}
    .unlock-controls button {{ border: 1px solid var(--green); color: white; background: var(--green); cursor: pointer; }}
    #unlock-error {{ color: #8b3e22; font-size: .85rem; }}
    h1 {{ font: 400 clamp(2.1rem, 6vw, 3.1rem)/1.1 Georgia, serif; letter-spacing: -.035em; margin: 1.4rem 0 1.2rem; }}
    h2 {{ margin: 0; font-size: 1.15rem; font-weight: 680; }}
    .validation {{ padding: .85rem 1rem; border-left: 3px solid var(--rule); }}
    .validation.blocked {{ background: #f8f0e4; border-color: #a66934; }}
    .validation.clear {{ background: #edf2ea; border-color: var(--green); }}
    .validation ul {{ margin: .65rem 0 0; padding: 0; list-style: none; }}
    .validation li {{ overflow-wrap: anywhere; }}
    .validation li + li {{ margin-top: .55rem; }}
    .validation li p {{ margin: 0; font-size: .9rem; }}
    .validation small {{ display: block; color: var(--muted); font-size: .78rem; }}
    .timing {{ display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: .7rem 1rem;
      border-bottom: 1px solid var(--rule); margin: 0 0 1.15rem; padding: .9rem 0; }}
    .timing dt {{ color: var(--muted); font-size: .78rem; }}
    .timing dd {{ margin: .12rem 0 0; font-size: .9rem; }}
    time span {{ display: block; font-variant-numeric: tabular-nums; }}
    .public-apps {{ margin: 0 0 1.15rem; }}
    .public-apps table {{ margin-top: .3rem; font-size: .9rem; }}
    .public-apps a {{ display: block; color: var(--green); font-size: .78rem; font-weight: 400; }}
    .public-apps th, .public-apps td {{ padding-top: .4rem; padding-bottom: .4rem; }}
    .published section {{ margin: .65rem 0 1rem; }}
    .published section > h3 {{ margin: 0 0 .25rem; color: var(--muted); font-size: .78rem; font-weight: 600; }}
    article + article {{ margin-top: .7rem; border-top: 1px solid var(--rule); padding-top: .6rem; }}
    article h4, article p {{ margin: 0 0 .15rem; }}
    article h4 {{ font-size: 1rem; }}
    table {{ border-collapse: collapse; width: 100%; table-layout: fixed; text-align: left; }}
    th, td {{ padding: .25rem .65rem .25rem 0; vertical-align: top; overflow-wrap: anywhere; }}
    thead th {{ color: var(--muted); font-weight: 500; font-size: .78rem; }}
    th:first-child {{ width: 38%; }}
    tbody tr {{ border-top: 1px solid var(--rule); }}
    tbody th {{ font-weight: 500; }}
    td {{ white-space: pre-wrap; font-variant-numeric: tabular-nums; }}
    td:last-child {{ color: var(--green); }}
    @media (max-width: 520px) {{
      .timing {{ grid-template-columns: 1fr; }}
      .timing div {{ display: grid; grid-template-columns: 1fr 1.6fr; gap: .5rem; align-items: baseline; }}
      .timing dd {{ margin: 0; }}
    }}
  </style>
</head>
<body>
  {prompt}
  <main id="status"{hidden}>
    <header>
      <p>Warrington Talking Trails</p>
      <a href="https://docs.google.com/spreadsheets/d/{SHEET_ID}/edit">Open master Sheet</a>
    </header>
    <h1>App data status</h1>
    <section id="live-check" class="validation" data-tabs="{live_tabs}">
      <h2>Live Sheet validation ({api_version})</h2>
      <p id="live-result" role="status">Enable JavaScript to check the live Sheet.</p>
      <button id="check-again" type="button" hidden>Check again</button>
      <ul id="live-errors"></ul>
    </section>
    <section class="published" id="pending-changes" hidden>
      <h2>Pending changes</h2>
      <div></div>
    </section>
    <dl class="timing">
      <div><dt>Last published data · {api_version}</dt><dd>{updated}</dd></div>
      <div><dt>Last deployed Sheet check</dt><dd>{checked}</dd></div>
      {schedule}
    </dl>
    <details><summary>Last deployed validation</summary>{validation}</details>
    {public_apps}
    <p><a href="https://github.com/ssuffian/warrington-beacons/actions/workflows/check-trail-data.yml">Scheduled publishing runs</a></p>
    <section class="published"><h2>Latest published changes</h2>{changes}</section>
  </main>
  <script type="module">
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
    const live = document.querySelector("#live-check");
    const result = document.querySelector("#live-result");
    const errors = document.querySelector("#live-errors");
    const retry = document.querySelector("#check-again");
    const pending = document.querySelector("#pending-changes");

    async function checkLiveSheet() {{
      retry.disabled = true;
      pending.hidden = true;
      errors.replaceChildren();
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
          worker.postMessage(JSON.parse(live.dataset.tabs));
        }});
        if (report.unavailable) throw new Error("Live check unavailable");
        const checked = new Date().toLocaleTimeString([], {{ hour: "numeric", minute: "2-digit" }});
        if (report.errors.length) {{
          live.classList.add("blocked");
          result.textContent = `Checked at ${{checked}} · ${{report.errors.length}} issue(s) block publication.`;
          for (const error of report.errors) {{
            const item = document.createElement("li");
            item.textContent = error.message;
            if (error.source) {{
              const source = document.createElement("small");
              source.textContent = error.source;
              item.append(source);
            }}
            errors.append(item);
          }}
        }} else {{
          live.classList.add("clear");
          const summary = report.changed ? "The Sheet passed validation. Changes are pending."
            : "The Sheet passed validation and matches the published data.";
          result.textContent = `Checked at ${{checked}} · ${{summary}}`;
          if (report.changed) {{
            // The release diff renderer escapes each Sheet value before producing HTML.
            pending.querySelector("div").innerHTML = report.changes;
            pending.hidden = false;
          }}
        }}
      }} catch {{
        result.textContent = "Live validation is unavailable. Try again or open the last deployed validation.";
      }} finally {{
        retry.disabled = false;
      }}
    }}
    retry.hidden = false;
    retry.addEventListener("click", checkLiveSheet);
    checkLiveSheet();

    const nextCheck = document.querySelector("#next-sheet-check");
    if (nextCheck) {{
      const scheduled = Date.parse(nextCheck.dateTime);
      const now = Date.now();
      if (now >= scheduled) {{
        const minute = 60000;
        const today = Math.floor(now / (1440 * minute)) * 1440 * minute;
        const slots = nextCheck.dataset.slots.split(",").map(Number);
        const elapsed = (now - today) / minute;
        const nextSlot = slots.find(slot => slot > elapsed) ?? slots[0] + 1440;
        const next = new Date(today + nextSlot * minute);
        nextCheck.dateTime = next.toISOString();
        const zone = "America/New_York";
        const date = next.toLocaleDateString("en-US", {{
          timeZone: zone, month: "long", day: "numeric", year: "numeric"
        }});
        const time = document.createElement("span");
        time.textContent = next.toLocaleTimeString("en-US", {{
          timeZone: zone, hour: "numeric", minute: "2-digit", second: "2-digit", timeZoneName: "short"
        }});
        nextCheck.replaceChildren(date, time);
      }}
    }}
  </script>
</body>
</html>
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--validation-report", type=Path)
    parser.add_argument("--checkpoint", type=Path)
    args = parser.parse_args()
    report = None
    if args.validation_report and args.validation_report.is_file():
        report = json.loads(args.validation_report.read_text(encoding="utf-8"))
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(build(report, os.environ.get("DATA_STATUS_PASSWORD")), encoding="utf-8")
    if args.checkpoint:
        commit = check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
        args.checkpoint.write_text(json.dumps(checkpoint(report, commit)) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
