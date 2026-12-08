"""Compare downloaded Sheet tabs with the last validation deployed to Pages."""

import argparse
import json
from pathlib import Path
from urllib.request import Request, urlopen

from fetch_master_sheet import tab_hashes


CHECKPOINT_URL = "https://trails.warringtoneac.org/data-status/checkpoint.json"
VALIDATION_STAGES = {"Sheet/KML", "JSON schema/relationships"}


def checkpoint(report, commit):
    if not report or not report.get("sheetTabs"):
        return {}
    problems = report["problems"]
    blocked = bool(problems) and all(item["stage"] in VALIDATION_STAGES for item in problems)
    # A clean but unpublished snapshot needs another release attempt until it is live.
    reusable = blocked or (not problems and report.get("matchesPublished") is True)
    return {"commit": commit, "sheetTabs": report["sheetTabs"], "reusable": reusable}


def matches(last, commit, hashes):
    return (
        isinstance(last, dict)
        and last.get("reusable") is True
        and last.get("commit") == commit
        and last.get("sheetTabs") == hashes
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("commit")
    args = parser.parse_args()
    try:
        request = Request(CHECKPOINT_URL, headers={"Cache-Control": "no-cache"})
        with urlopen(request, timeout=10) as response:
            last = json.load(response)
    except (OSError, ValueError):
        print("No usable deployed validation checkpoint. Running a full check.")
        return 1
    if matches(last, args.commit, tab_hashes(args.source)):
        print("The Sheet and repository match the last deployed validation. Skipping the release check.")
        return 0
    print("The Sheet or repository changed, or the last release needs a retry.")
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
