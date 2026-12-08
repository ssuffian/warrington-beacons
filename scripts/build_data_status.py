"""Render the public status page for the committed v3 app data."""

import argparse
from datetime import datetime, timedelta, timezone
from html import escape
import json
from pathlib import Path
import re
from subprocess import check_output
from zoneinfo import ZoneInfo

from fetch_master_sheet import SHEET_ID

ROOT = Path(__file__).resolve().parents[1]
APP_DATA = "server/api/v3/trails.json"
DAILY_CHECK = ROOT / ".github/workflows/check-trail-data.yml"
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


def load_snapshot(commit):
    return json.loads(check_output(["git", "show", f"{commit}:{APP_DATA}"], cwd=ROOT))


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
    return f'<time datetime="{eastern.isoformat()}">{eastern:%B} {eastern.day}, {eastern:%Y} at {clock}</time>'


def render_next_check(now):
    schedule = re.search(r"""(?m)^\s*- cron: ['"](\d{1,2}) (\d{1,2}) \* \* \*['"]""",
                         DAILY_CHECK.read_text(encoding="utf-8"))
    if schedule is None:
        return ""
    minute, hour = map(int, schedule.groups())
    next_check = now.replace(hour=hour, minute=minute, second=0, microsecond=0)
    if next_check <= now:
        next_check += timedelta(days=1)
    time = display_datetime(next_check).replace("<time ", '<time id="next-sheet-check" ', 1)
    return f'<p class="checked">Next scheduled release check {time}</p>'


def render_validation(report):
    next_check = render_next_check(datetime.now(timezone.utc))
    if report is None:
        return f'<section class="validation"><h2>Sheet check unavailable</h2>{next_check}</section>'

    checked = display_datetime(datetime.fromisoformat(report["checkedAt"]))
    time = f'<p class="checked">Sheet checked {checked}</p>{next_check}'
    if tabs := report.get("sheetTabs"):
        time += (
            f'<p id="sheet-freshness" class="checked" role="status" data-tabs="{escape(json.dumps(tabs))}">'
            'Live Sheet comparison requires JavaScript.</p>'
        )
    if report["status"] == "PASSED":
        headings = {True: "Sheet matches published app data", False: "Sheet has unpublished changes"}
        heading = headings.get(report.get("matchesPublished"), "Sheet passed validation")
        return f'<section class="validation"><h2>{heading}</h2>{time}</section>'

    problems = {}
    for item in report["problems"]:
        if item["stage"] in ("Input/runtime", "Generator"):
            problems[("The Sheet or map data could not be checked.", "")] = None
            continue
        issue = item["issue"]
        for version in ("v2", "v3"):
            issue = issue.removeprefix(f"{version} requires ")
        if issue.startswith("one Major per location. "):
            issue = "The apps support " + issue
        if item["source"]:
            label = item["source"]
        elif item["stage"] == "Sheet/KML":
            label = item["record"]
        else:
            label = "App data"
        problems[(issue, label)] = None
    issues = "".join(
        f'<li>{escape(issue)}{f"<small>{escape(label)}</small>" if label else ""}</li>'
        for issue, label in problems
    )
    unavailable = all(item["stage"] in ("Input/runtime", "Generator") for item in report["problems"])
    heading = "Sheet check unavailable" if unavailable else "Update blocked"
    return f'<section class="validation"><h2>{heading}</h2>{time}<ul>{issues}</ul></section>'


def build(report=None):
    # Read the release from the same checkout that supplies the Pages artifact.
    release, *history = check_output(
        ["git", "log", "--first-parent", "-2", "--format=%H %cI", "--", APP_DATA],
        cwd=ROOT,
        text=True,
    ).splitlines()
    commit, timestamp = release.split()
    previous = load_snapshot(history[0].split()[0]) if history else {}
    updated = display_datetime(datetime.fromisoformat(timestamp))
    changes = render_changes(previous, load_snapshot(commit))
    validation = render_validation(report)
    return f"""<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>App data changes | Warrington Talking Trails</title>
  <style>
    :root {{ color-scheme: light; color: #202924; background: #fcfcf9; font: 1rem/1.5 system-ui, sans-serif; }}
    body {{ margin: 0; }}
    main {{ max-width: 40rem; margin: 0 auto; padding: clamp(1.75rem, 5vw, 3rem) 1.25rem 2rem; }}
    header {{ border-bottom: 1px solid #b8c4b9; padding-bottom: .85rem; }}
    h1 {{ font: 400 clamp(1.9rem, 5vw, 2.45rem)/1.15 Georgia, serif; letter-spacing: -.025em; margin: 0; }}
    header p {{ margin: .35rem 0 0; font-size: .875rem; color: #536258; }}
    header a {{ color: #254d37; text-underline-offset: .15em; }}
    section {{ margin: 1.1rem 0 1.5rem; }}
    h2 {{ margin: 0 0 .35rem; font-size: 1rem; font-weight: 650; }}
    .published section {{ margin: .5rem 0 1rem; }}
    .published section > h3 {{ margin: 0 0 .35rem; color: #536258; font-size: .8rem; font-weight: 600; }}
    .validation {{ padding-bottom: .75rem; border-bottom: 1px solid #b8c4b9; }}
    .validation h2 {{ color: #202924; font-size: 1rem; margin: 0; }}
    .validation .checked, .validation small {{ color: #536258; font-size: .8rem; }}
    .validation .checked {{ margin: .15rem 0; }}
    .validation ul {{ margin: .45rem 0 0; padding-left: 1.15rem; }}
    .validation li + li {{ margin-top: .4rem; }}
    .validation small {{ display: block; }}
    article + article {{ margin-top: .9rem; border-top: 1px solid #dce2da; padding-top: .65rem; }}
    article h4 {{ margin: 0 0 .15rem; font-size: 1.05rem; font-weight: 650; }}
    article p {{ margin: .1rem 0; }}
    table {{ border-collapse: collapse; width: 100%; table-layout: fixed; text-align: left; }}
    th, td {{ padding: .3rem .65rem .3rem 0; vertical-align: top; overflow-wrap: anywhere; }}
    thead th {{ color: #536258; font-weight: 500; font-size: .8rem; }}
    th:first-child {{ width: 32%; }}
    tbody tr {{ border-top: 1px solid #dce2da; }}
    tbody th {{ font-weight: 500; }}
    td {{ white-space: pre-wrap; font-variant-numeric: tabular-nums; }}
    td:last-child {{ color: #254d37; }}
  </style>
</head>
<body>
  <main>
    <header>
      <h1>App data changes</h1>
      <p>Last updated {updated}</p>
      <p><a href="https://docs.google.com/spreadsheets/d/{SHEET_ID}/edit">Open master Sheet</a></p>
    </header>
    {validation}
    <section class="published"><h2>Latest published changes</h2>{changes}</section>
  </main>
  <script type="module">
    const nextCheck = document.querySelector("#next-sheet-check");
    if (nextCheck) {{
      const scheduled = Date.parse(nextCheck.dateTime);
      const elapsed = Date.now() - scheduled;
      if (elapsed >= 0) {{
        const day = 24 * 60 * 60 * 1000;
        const next = new Date(scheduled + (Math.floor(elapsed / day) + 1) * day);
        nextCheck.dateTime = next.toISOString();
        nextCheck.textContent = new Intl.DateTimeFormat("en-US", {{
          timeZone: "America/New_York", month: "long", day: "numeric", year: "numeric",
          hour: "numeric", minute: "2-digit", second: "2-digit", timeZoneName: "short"
        }}).format(next);
      }}
    }}
    const freshness = document.querySelector("#sheet-freshness");
    if (freshness) {{
      freshness.textContent = "Checking for newer Sheet edits…";
      try {{
        const tabs = Object.entries(JSON.parse(freshness.dataset.tabs));
        const checks = await Promise.all(tabs.map(async ([url, expected]) => {{
          const response = await fetch(url, {{
            cache: "no-store", credentials: "omit", signal: AbortSignal.timeout(10000)
          }});
          if (!response.ok) throw new Error("Sheet export unavailable");
          const hash = await crypto.subtle.digest("SHA-256", await response.arrayBuffer());
          const actual = Array.from(new Uint8Array(hash), byte => byte.toString(16).padStart(2, "0")).join("");
          return actual === expected;
        }}));
        freshness.textContent = checks.every(Boolean)
          ? "These results match the current Sheet."
          : "The Sheet has changed since this check. These results reflect an earlier version.";
      }} catch {{
        freshness.textContent = "Could not check for newer Sheet edits.";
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
    args = parser.parse_args()
    report = None
    if args.validation_report and args.validation_report.is_file():
        report = json.loads(args.validation_report.read_text(encoding="utf-8"))
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(build(report), encoding="utf-8")


if __name__ == "__main__":
    main()
