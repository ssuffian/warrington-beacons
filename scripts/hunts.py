"""Build and check scavenger hunt data from the master Sheet's hunt tabs.

Hunts have their own contract (server/api/hunt/v1/) so a mistake in a hunt tab
never blocks trail data, and trail API versions stay frozen.
"""
import argparse
import csv
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
HUNT_API = ROOT/'server/api/hunt/v1'
HUNT_TABS = {
    'Badges': ('badgeKey', 'badgeName', 'location', 'status'),
    'Hunt Items': ('itemKey', 'badges', 'order', 'title', 'instructions', 'type', 'status'),
    'Hunt Dots': ('code', 'itemKey', 'location', 'status'),
}
STATUSES = ('Draft', 'Active', 'Retired')
TYPES = ('photo', 'nfc')
# What a photo item's picture can be checked for. The apps match these words.
LOOK_FOR = ('spiderweb', 'flower', 'leaves', 'nature')
KEY = re.compile(r'[a-z0-9]+(-[a-z0-9]+)*')
CODE = re.compile(r'[2-9A-HJKMNP-Z]{5}')


def read_tabs(directory):
    """Read the hunt CSV files that exist into {tab: rows}."""
    result = {}
    for tab in HUNT_TABS:
        path = Path(directory)/f'{tab}.csv'
        if path.is_file():
            with path.open(newline='', encoding='utf-8-sig') as stream:
                result[tab] = list(csv.DictReader(stream, restval=''))
    return result


def tabs_present(rows):
    """Whether all three tabs exist. Google returns the first tab of the Sheet
    when a named tab is missing, so recognise each tab by its headers."""
    return all(rows.get(tab) and set(headers) <= set(rows[tab][0]) for tab, headers in HUNT_TABS.items())


def _order(value):
    number = float(value)
    if not number.is_integer():
        raise ValueError(value)
    return int(number)


def build_hunts(rows, locations):
    """Return (document, errors, warnings) for the three hunt tabs."""
    errors, warnings = [], []
    names = {location['id']: location['name'] for location in locations}

    def fail(tab, number, issue, record=''):
        errors.append({'record': record or f'{tab} row {number}', 'issue': issue, 'source': f'{tab} row {number}'})

    def entries(tab):
        for number, row in enumerate(rows[tab], 2):
            values = {key: (row.get(key) or '').strip() for key in (*HUNT_TABS[tab], 'lookFor')}
            if any(values.values()):
                if values['status'] not in STATUSES:
                    fail(tab, number, f'Invalid status: {values["status"]}')
                yield number, values

    badges = {}
    for number, row in entries('Badges'):
        key, location = row['badgeKey'], row['location']
        if not KEY.fullmatch(key):
            fail('Badges', number, f'Invalid badgeKey: {key}')
        if not row['badgeName']:
            fail('Badges', number, 'Missing badgeName')
        if not location:
            fail('Badges', number, 'Missing location')
        elif location not in names:
            fail('Badges', number, f'Unknown location: {location}')
        elif key in badges:
            fail('Badges', number, f'Duplicate badgeKey: {key}')
        else:
            badges[key] = {**row, 'number': number}

    items = {}
    for number, row in entries('Hunt Items'):
        key = row['itemKey']
        if not KEY.fullmatch(key):
            fail('Hunt Items', number, f'Invalid itemKey: {key}')
        row['badges'] = [badge.strip() for badge in row['badges'].split(',') if badge.strip()]
        if not row['badges']:
            fail('Hunt Items', number, 'Missing badges')
        for badge in row['badges']:
            if badge not in badges:
                fail('Hunt Items', number, f'Unknown badge: {badge}')
        if row['lookFor'] and (row['lookFor'] not in LOOK_FOR or row['type'] != 'photo'):
            fail('Hunt Items', number, f'Invalid lookFor: {row["lookFor"]}')
        for field in ('title', 'instructions'):
            if not row[field]:
                fail('Hunt Items', number, f'Missing {field}')
        if row['type'] not in TYPES:
            fail('Hunt Items', number, f'Invalid type: {row["type"]}')
        try:
            row['order'] = _order(row['order'])
        except (ValueError, OverflowError):
            fail('Hunt Items', number, f'Invalid order: {row["order"]}')
            row['order'] = 0
        if key in items:
            fail('Hunt Items', number, f'Duplicate itemKey: {key}')
        else:
            items[key] = {**row, 'number': number}

    dots, seen = {}, set()
    for number, row in entries('Hunt Dots'):
        code, location = row['code'].upper(), row['location']
        if not CODE.fullmatch(code):
            fail('Hunt Dots', number, f'Invalid code: {row["code"]}')
        elif code in seen:
            fail('Hunt Dots', number, f'Duplicate code: {code}')
        seen.add(code)
        if not location:
            fail('Hunt Dots', number, 'Missing location')
            continue
        if location not in names:
            fail('Hunt Dots', number, f'Unknown location: {location}')
            continue
        item = items.get(row['itemKey'])
        parks = {badges[badge]['location'] for badge in item['badges'] if badge in badges} if item else set()
        if not item or item['type'] != 'nfc' or location not in parks:
            fail('Hunt Dots', number, f'Dot does not match an NFC item: {code}')
            continue
        dots.setdefault((location, row['itemKey']), []).append((code, row['status']))

    document = {'hunts': []}
    for key, badge in badges.items():
        if badge['status'] == 'Retired':
            continue
        location = badge['location']
        # A Draft badge is a preview, so it also includes Draft items and dots.
        included = ('Active',) if badge['status'] == 'Active' else ('Active', 'Draft')
        chosen = sorted((item for item in items.values() if key in item['badges'] and item['status'] in included),
                        key=lambda item: (item['order'], item['number']))
        published = []
        for item in chosen:
            codes = [code for code, status in dots.get((location, item['itemKey']), []) if status in included]
            if item['type'] == 'nfc' and not codes:
                issue = f'No active dot for {item["itemKey"]} at {location}'
                if badge['status'] == 'Active':
                    fail('Hunt Items', item['number'], issue)
                else:
                    warnings.append(issue)
            published.append({'id': item['itemKey'], 'title': item['title'], 'instructions': item['instructions'],
                              'type': item['type'], 'codes': codes,
                              **({'lookFor': item['lookFor']} if item['lookFor'] else {})})
        if not published:
            issue = f'No items for badge {key}'
            if badge['status'] == 'Active':
                fail('Badges', badge['number'], issue)
            else:
                warnings.append(issue)
        document['hunts'].append({'id': key, 'badge': badge['badgeName'], 'location': location,
                                  'name': names[location], 'status': badge['status'], 'items': published})
    return document, errors, warnings


def contract_errors(document):
    """Check a hunt document against its schema and cross-record rules."""
    from jsonschema import Draft202012Validator
    schema = json.loads((HUNT_API/'schema.json').read_text())
    problems = [f'{error.json_path}: {error.message}' for error in Draft202012Validator(schema).iter_errors(document)]
    if problems:
        return problems

    def duplicates(label, values):
        problems.extend(f'Duplicate {label}: {value}' for value in sorted({v for v in values if values.count(v) > 1}))

    duplicates('hunt', [hunt['id'] for hunt in document['hunts']])
    # Two badges at a park may share an item and its dots, but a code never means two things.
    meanings = {(code, hunt['location'], item['id']) for hunt in document['hunts']
                for item in hunt['items'] for code in item['codes']}
    duplicates('code', [code for code, _, _ in meanings])
    for hunt in document['hunts']:
        duplicates(f'item in {hunt["id"]}', [item['id'] for item in hunt['items']])
        problems.extend(f'Photo item has codes: {item["id"]}' for item in hunt['items']
                        if item['type'] == 'photo' and item['codes'])
    return problems


def serialize(document):
    return json.dumps(document, indent=2, ensure_ascii=False, sort_keys=True) + '\n'


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', type=Path, required=True, help='Hunt JSON file to check')
    args = parser.parse_args()
    problems = contract_errors(json.loads(args.check.read_text()))
    for problem in problems:
        print(problem)
    if not problems:
        print(f'{args.check} satisfies the hunt contract')
    return 1 if problems else 0


if __name__ == '__main__':
    raise SystemExit(main())
