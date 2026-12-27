"""Download the public master Google Sheet tabs as CSV files."""
import argparse
from hashlib import sha256
from pathlib import Path
from urllib.parse import quote
from urllib.request import urlopen

TABS = ("Beacons", "Locations", "Trails", "Stop Content")
SHEET_ID = "1Pl3uBhqcJbEpxifa4ko2-RpFK4rOT44P"


def tab_urls(sheet_id, tabs=TABS):
    # Each tab has one header row. Auto-detection can absorb the first data row.
    base = f"https://docs.google.com/spreadsheets/d/{quote(sheet_id, safe='')}/gviz/tq"
    return {tab: f"{base}?tqx=out:csv&headers=1&sheet={quote(tab)}" for tab in tabs}


def tab_gids(sheet_id=SHEET_ID, timeout=20):
    """Return {tab name: gid} from the public Sheet. Gids change when tabs are
    re-created (for example when the workbook is re-uploaded), so look them up."""
    import re
    url = f"https://docs.google.com/spreadsheets/d/{quote(sheet_id, safe='')}/htmlview"
    with urlopen(url, timeout=timeout) as response:
        page = response.read().decode("utf-8", "replace")
    return dict(re.findall(r'\{name: "([^"]+)", pageUrl: "[^"]*?gid=(\d+)', page))


def tab_hashes(directory, sheet_id=SHEET_ID):
    return {
        url: sha256((directory / f"{tab}.csv").read_bytes()).hexdigest()
        for tab, url in tab_urls(sheet_id).items()
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("sheet_id")
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    for tab, url in tab_urls(args.sheet_id).items():
        data = urlopen(url, timeout=30).read()
        (args.output/f"{tab}.csv").write_bytes(data)
        print(f"Downloaded {tab}: {len(data)} bytes")


if __name__ == "__main__":
    main()
