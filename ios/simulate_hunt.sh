#!/usr/bin/env bash
#
# Tap a scavenger hunt dot in the booted simulator's DEBUG build.
#
# Usage: ./simulate_hunt.sh CODE        # a code from server/api/hunt/v1/hunts.json
set -euo pipefail

[ $# -eq 1 ] || { sed -n '3,5p' "$0" | sed 's/^# \{0,1\}//'; exit 1; }
xcrun simctl openurl "${SIMULATOR:-booted}" "warringtontalkingtrails://hunt?c=$1"
