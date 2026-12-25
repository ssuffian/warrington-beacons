#!/usr/bin/env bash
#
# Open a scavenger hunt dot's link in the installed app, as tapping its NFC dot does.
#
# Usage: ./simulate_hunt.sh CODE        # a code from server/api/hunt/v1/hunts.json
set -euo pipefail

[ $# -eq 1 ] || { sed -n '3,5p' "$0" | sed 's/^# \{0,1\}//'; exit 1; }
ADB="${ADB:-$(command -v adb || echo "$HOME/Library/Android/sdk/platform-tools/adb")}"
"$ADB" shell am start -a android.intent.action.VIEW \
    -d "https://trails.warringtoneac.org/hunt/t/?c=$1" org.warringtontownship.talkingtrails
