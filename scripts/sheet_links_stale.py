"""Report whether the deployed status page links to outdated Sheet tab IDs.

Re-uploading the master workbook gives every tab a new gid. The status page
records gids when it is built, so its Sheet row links break until the next
deploy. Prints "stale" when the live gids differ from the deployed page's,
"current" when they match, and "unknown" when either cannot be read (so a
transient fetch error never causes a deploy).
"""
import json
import re
import sys
from urllib.request import urlopen

from fetch_master_sheet import SHEET_ID, tab_gids

STATUS_URL = "https://trails.warringtoneac.org/status/"


def deployed_gids(page):
    match = re.search(r"const sheetTabs = (\{.*?\});", page)
    return json.loads(match.group(1)) if match else None


def main():
    try:
        live = tab_gids(SHEET_ID)
        with urlopen(STATUS_URL, timeout=20) as response:
            deployed = deployed_gids(response.read().decode("utf-8", "replace"))
    except OSError as error:
        print(f"unknown ({error})", file=sys.stderr)
        print("unknown")
        return
    if not live or deployed is None:
        print("unknown")
    else:
        print("current" if live == deployed else "stale")


if __name__ == "__main__":
    main()
