#!/usr/bin/env bash
#
# Fake a trail beacon on a connected device/emulator running a DEBUG build of the app.
# (Backed by FakeBeaconReceiver, which only exists in debug builds.)
#
# Usage:
#   ./simulate_beacon.sh <major/minor> [distance-meters]  # one beacon, e.g. 17/1016
#   ./simulate_beacon.sh 17/1016:2.5 6000/6001:10         # several beacons at once
#   ./simulate_beacon.sh clear                            # walk out of range of everything
#   ./simulate_beacon.sh walk [trail-id] [seconds]        # walk a trail's beacon stops (default green-trail)
#
# Each beacon is its own Major and Minor (beaconMajor/beaconMinor in server/api/v5/trails.json).
#
# The app only announces a landmark once it's been seen 3 times within 30 meters
# (see AnnouncementGate), so a single call does nothing by design — send the same
# minor 3 times, a second or so apart, to trigger an announcement. Distances of 30m
# or more are ignored entirely. Note: three calls with the *exact* same distance
# collapse into one update (the underlying beacon state is a StateFlow, which drops
# consecutive equal values), so the gate never reaches 3 sightings — vary the
# distance slightly on each call (e.g. 2.0, 2.01, 2.02) to be sure each one lands.
set -euo pipefail

PKG="org.warringtontownship.parks.android"
RECEIVER="$PKG/.beacon.FakeBeaconReceiver"
ACTION_SET="org.warringtontownship.parks.FAKE_BEACON"
ACTION_CLEAR="org.warringtontownship.parks.FAKE_BEACON_CLEAR"

ADB="${ADB:-$(command -v adb || echo "$HOME/Library/Android/sdk/platform-tools/adb")}"
if ! "$ADB" get-state >/dev/null 2>&1; then
    echo "error: no device/emulator connected (checked: $ADB)" >&2
    exit 1
fi

usage() { sed -n '3,11p' "$0" | sed 's/^# \{0,1\}//'; exit 1; }

send_one() { # major/minor [distance]
    "$ADB" shell am broadcast -n "$RECEIVER" -a "$ACTION_SET" \
        --ei major "${1%/*}" --ei minor "${1#*/}" --ef distance "${2:-1.0}" >/dev/null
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
        "$ADB" shell am broadcast -n "$RECEIVER" -a "$ACTION_CLEAR" >/dev/null
        echo "cleared all fake beacons"
        ;;
    walk )
        trail_beacons "${2:-green-trail}" | while read -r beacon name; do
            echo "-> $name"
            # Three sightings open the stop (see AnnouncementGate).
            for distance in 2.0 2.01 2.02; do send_one "$beacon" "$distance"; sleep 1; done
            sleep "${3:-8}"
        done
        "$ADB" shell am broadcast -n "$RECEIVER" -a "$ACTION_CLEAR" >/dev/null
        echo "walk finished, beacons cleared"
        ;;
    */*:* )
        spec=$(IFS=,; echo "$*")
        "$ADB" shell am broadcast -n "$RECEIVER" -a "$ACTION_SET" --es beacons "$spec" >/dev/null
        echo "faked beacons: $spec"
        ;;
    */* )
        send_one "$1" "${2:-}"
        ;;
    * ) usage ;;
esac
