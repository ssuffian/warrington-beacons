"""Validate the live browser snapshot with the release generator."""

import json
import xml.etree.ElementTree as ET

from build_data_status import APP_DATA, render_changes
from check_hunts import evaluate
from hunts import HUNT_API, HUNT_TABS, build_hunts, read_tabs, tabs_present
from master_sheet import APP_UPDATE_REQUIRED, ROOT, requires_app_update, tables, validate

VERSION = (ROOT / APP_DATA).parent.name


class LiveCheck:
    def __init__(self):
        self.source = ROOT / "sheet"
        self.api = ROOT / "server" / "api" / VERSION
        self.kml = ROOT / "server" / "talking-trails.kml"
        self.requirement = (ROOT / "scripts" / "requirements-api-contract.txt").read_text().strip()
        self.published = json.loads((self.api / "trails.json").read_text())
        self.rows = {}
        try:
            self.rows = tables(self.source)
            self.candidate, self.errors = validate(self.rows, self.kml, VERSION, self.published["locations"])
        except (ValueError, KeyError, ET.ParseError) as error:
            self.errors = [{"record": "Input", "issue": str(error)}]
        self.hunt_rows = read_tabs(self.source)

    @property
    def needs_contract(self):
        """Whether trail or hunt rows are clean enough to need the JSON Schema library."""
        return not self.errors or (tabs_present(self.hunt_rows)
                                   and not build_hunts(self.hunt_rows, self.published["locations"])[1])

    def hunts(self):
        """Hunt tabs are reported apart from trail data; neither blocks the other."""
        if len(self.hunt_rows) != len(HUNT_TABS):
            return {"status": "UNAVAILABLE", "errors": [], "warnings": [], "changed": False}
        published = json.loads((HUNT_API / "hunts.json").read_text())
        report = evaluate(self.hunt_rows, published, self.published["locations"])
        return {
            "status": report["status"],
            "errors": [{"message": problem["issue"], "source": problem["source"]} for problem in report["problems"]],
            "warnings": report["warnings"],
            "changed": report["changed"],
        }

    def result(self):
        errors = [{"message": error["issue"],
                   "source": locate(self.rows, error["record"]) or error["record"]}
                  for error in self.errors]
        app_update = any(requires_app_update(error["message"]) for error in errors)
        if not errors:
            from validate_api_contract import candidate_issues
            schema = json.loads((self.api / "schema.json").read_text())
            violations = candidate_issues(schema, self.candidate)
            app_update = any(incompatible for _, incompatible in violations)
            errors = [{"message": issue, "source": ""} for issue, _ in violations]
        data_changed = not errors and self.candidate != self.published
        map_changed = not errors and self.kml.read_bytes() != (self.api / "talking-trails.kml").read_bytes()
        changes = render_changes(self.published, self.candidate) if data_changed else ""
        if map_changed:
            changes = "<p>The KML map file has unpublished changes.</p>" + changes
        return json.dumps({
            "errors": errors,
            "appUpdateRequired": app_update,
            "summary": APP_UPDATE_REQUIRED if app_update else "",
            "changed": data_changed or map_changed,
            "changes": changes,
            "hunts": self.hunts(),
        })


def locate(rows, record):
    for tab, column, key in (("Beacons", "recordKey", record),
                             ("Locations", "id", record.removeprefix("Location ")),
                             ("Trails", "id", record.removeprefix("Trail "))):
        matches = [str(number) for number, row in enumerate(rows.get(tab, []), 2)
                   if row.get(column) and row[column] == key]
        if matches:
            return f'{tab} {"row" if len(matches) == 1 else "rows"} {", ".join(matches)}'
    return ""
