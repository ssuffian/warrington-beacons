"""Package the same checkout used to publish the status page for browser validation."""

import argparse
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

from status_validation import ROOT, VERSION


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    names = (
        "scripts/build_data_status.py",
        "scripts/check_hunts.py",
        "scripts/fetch_master_sheet.py",
        "scripts/hunts.py",
        "scripts/master_sheet.py",
        "scripts/status_validation.py",
        "scripts/validate_api_contract.py",
        "scripts/requirements-api-contract.txt",
        "server/talking-trails.kml",
        "server/api/hunt/v1/schema.json",
        "server/api/hunt/v1/hunts.json",
        *(f"server/api/{VERSION}/{name}" for name in ("schema.json", "trails.json", "talking-trails.kml")),
    )
    with ZipFile(args.output, "w", compression=ZIP_DEFLATED) as bundle:
        for name in names:
            bundle.write(ROOT / name, name)
        # Validation only checks that the committed image file exists.
        for path in sorted((ROOT / "server").rglob("*")):
            if path.is_file() and path != args.output.resolve() and str(path.relative_to(ROOT)) not in names:
                bundle.writestr(str(path.relative_to(ROOT)), b"")


if __name__ == "__main__":
    main()
