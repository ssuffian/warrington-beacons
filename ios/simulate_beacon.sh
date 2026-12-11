#!/usr/bin/env bash
#
# Fake a trail beacon on a booted iOS simulator running a DEBUG build of the app.
# (Backed by the warringtontalkingtrails:// URL handler, which only acts in debug builds.)
#
# Usage:
#   ./simulate_beacon.sh <major/minor> [distance-meters]  # one beacon, e.g. 17/1016
#   ./simulate_beacon.sh clear                            # walk out of range
#   ./simulate_beacon.sh walk [trail-id] [seconds]        # walk a trail's beacon stops (default green-trail)
#
# Each beacon is its own Major and Minor (beaconMajor/beaconMinor in server/api/v5/trails.json).
# Note: opening a URL briefly foregrounds the app if it was backgrounded.
set -euo pipefail

usage() { sed -n '3,10p' "$0" | sed 's/^# \{0,1\}//'; exit 1; }

send_one() { # major/minor [distance]
    xcrun simctl openurl booted "warringtontalkingtrails://fakebeacon?major=${1%/*}&minor=${1#*/}&distance=${2:-1.0}"
    echo "faked beacon $1 at ${2:-1.0} m"
}

trail_beacons() { # trail-id -> "major/minor name" lines from the published v5 data
    python3 - "$(dirname "$0")/../server/api/v5/trails.json" "$1" <<'PYEOF'
import json, sys
data = json.load(open(sys.argv[1]))
places = {p["id"]: p for p in data["landmarks"]}
trail = next((t for t in data["trails"] if t["id"] == sys.argv[2]), None)
if trail is None:
    sys.exit(f"unknown trail {sys.argv[2]!r}; try one of: " + ", ".join(t["id"] for t in data["trails"]))
for stop in trail["boundaryCoordinates"]:
    place = places.get(stop.get("landmarkId"), {})
    if "beaconMajor" in place:
        print(f'{place["beaconMajor"]}/{place["beaconMinor"]} {place["name"]}')
PYEOF
}

case "${1:-}" in
    "" ) usage ;;
    clear )
        xcrun simctl openurl booted "warringtontalkingtrails://fakebeacon/clear"
        echo "cleared all fake beacons"
        ;;
    walk )
        trail_beacons "${2:-green-trail}" | while read -r beacon name; do
            echo "-> $name"
            send_one "$beacon" 2.0
            sleep "${3:-8}"
        done
        xcrun simctl openurl booted "warringtontalkingtrails://fakebeacon/clear"
        echo "walk finished, beacons cleared"
        ;;
    */* )
        send_one "$1" "${2:-}"
        ;;
    * ) usage ;;
esac
