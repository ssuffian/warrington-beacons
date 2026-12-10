"""Prepare the per-beacon UUID migration from a master Sheet export."""

import argparse
import json
from pathlib import Path
from uuid import UUID

from master_sheet import ROOT, tables

UUID_FIELDS = ('iBeaconUUID', 'altBeaconUUID')


def migrate(source, legacy):
    locations = {row['id']: row for row in source['Locations']}
    legacy_locations = {row['id']: row for row in legacy['locations']}
    missing = []
    for row in source['Beacons']:
        if not str(row.get('id', '')).strip():
            row.update({field: '' for field in UUID_FIELDS})
            continue
        location_id = row.get('location')
        location = locations.get(location_id, {})
        if row.get('beaconMajor', '') == '':
            row['beaconMajor'] = location.get('beaconMajorCode') or legacy_locations.get(location_id, {}).get('beaconMajorCode', '')
        if not any(row.get(field) for field in UUID_FIELDS):
            for field in UUID_FIELDS:
                value = location.get(field, '')
                row[field] = str(UUID(value)) if value else ''
        if row.get('beaconMajor', '') == '' or not any(row.get(field) for field in UUID_FIELDS):
            missing.append(row['recordKey'])

    for location in source['Locations']:
        for field in (*UUID_FIELDS, 'beaconMajorCode'):
            location.pop(field, None)
    return missing


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    source = tables(args.source)
    legacy = json.loads((ROOT/'server/api/v3/trails.json').read_text())
    missing = migrate(source, legacy)
    args.output.write_text(json.dumps(source, ensure_ascii=False, indent=2) + '\n')
    if missing:
        print('Rows without a complete beacon assignment: ' + ', '.join(missing))


if __name__ == '__main__':
    main()
