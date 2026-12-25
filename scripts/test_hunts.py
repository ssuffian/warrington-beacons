import copy
import json
from pathlib import Path
import unittest

from hunts import build_hunts, contract_errors, read_tabs, tabs_present

ROOT = Path(__file__).resolve().parents[1]
LOCATIONS = json.loads((ROOT/'server/api/v5/trails.json').read_text())['locations']
STARTER = ROOT/'scripts/fixtures/hunts'


class HuntsTest(unittest.TestCase):
    def setUp(self):
        self.rows = read_tabs(STARTER)

    def build(self):
        return build_hunts(self.rows, LOCATIONS)

    def assertIssue(self, issue, source):
        _, errors, _ = self.build()
        self.assertIn((issue, source), [(e['issue'], e['source']) for e in errors])

    def activate(self, index=0):
        self.rows['Badges'][index]['status'] = 'Active'

    def item_row(self, key):
        return next(row for row in self.rows['Hunt Items'] if row['itemKey'] == key)

    def test_starter_rows_make_four_ten_item_hunts(self):
        data, errors, warnings = self.build()
        self.assertEqual((errors, warnings), ([], []))
        self.assertEqual([len(h['items']) for h in data['hunts']], [10] * 4)
        self.assertEqual([h['name'] for h in data['hunts']],
                         ['Lions Pride Park', 'Lower Nike Park', 'Mill Creek Park', 'Weisel Preserve'])
        self.assertEqual(contract_errors(data), [])

    def test_published_file_matches_the_starter_contract(self):
        published = json.loads((ROOT/'server/api/hunt/v1/hunts.json').read_text())
        self.assertEqual(contract_errors(published), [])

    def test_missing_tab_is_not_set_up(self):  # Google returns the Guide tab instead
        self.assertTrue(tabs_present(self.rows))
        self.rows['Badges'] = [{'topic': 'Start here', 'guidance': 'x'}]
        self.assertFalse(tabs_present(self.rows))

    def test_absent_tab_is_not_set_up(self):
        del self.rows['Hunt Dots']
        self.assertFalse(tabs_present(self.rows))

    def test_blank_rows_are_ignored(self):
        before = self.build()
        for rows in self.rows.values():
            rows.append(dict.fromkeys(rows[0], ''))
        self.assertEqual(self.build(), before)

    def test_unknown_locations(self):
        for tab, number in (('Badges', 2), ('Hunt Dots', 2)):
            with self.subTest(tab=tab):
                self.rows = read_tabs(STARTER)
                self.rows[tab][number - 2]['location'] = 'nowhere'
                self.assertIssue('Unknown location: nowhere', f'{tab} row {number}')

    def test_blank_hunt_and_dot_locations(self):
        for tab in ('Badges', 'Hunt Dots'):
            with self.subTest(tab=tab):
                self.rows = read_tabs(STARTER)
                self.rows[tab][0]['location'] = ''
                self.assertIssue('Missing location', f'{tab} row 2')

    def test_duplicates(self):
        self.rows['Badges'].append(dict(self.rows['Badges'][0]))
        self.assertIssue('Duplicate badgeKey: lions-pride-park', 'Badges row 6')
        self.rows['Hunt Items'].append(dict(self.rows['Hunt Items'][0]))
        self.assertIssue('Duplicate itemKey: spider-web', 'Hunt Items row 21')
        first = self.rows['Hunt Dots'][0]
        self.rows['Hunt Dots'].append({**first, 'code': first['code'].lower()})
        self.assertIssue(f'Duplicate code: {first["code"]}', 'Hunt Dots row 16')

    def test_invalid_item_values(self):
        for field, value, issue in (
            ('title', ' ', 'Missing title'), ('instructions', '', 'Missing instructions'),
            ('itemKey', 'Spider Web', 'Invalid itemKey: Spider Web'), ('type', 'video', 'Invalid type: video'),
            ('status', 'Maybe', 'Invalid status: Maybe'), ('order', 'first', 'Invalid order: first'),
        ):
            with self.subTest(field=field):
                self.rows = read_tabs(STARTER)
                self.rows['Hunt Items'][0][field] = value
                self.assertIssue(issue, 'Hunt Items row 2')

    def test_look_for_is_published_only_when_set(self):
        items = {item['id']: item for item in self.build()[0]['hunts'][0]['items']}
        self.assertEqual(items['spider-web']['lookFor'], 'spiderweb')
        self.assertNotIn('lookFor', items['invasive-plant'])

    def test_look_for_column_is_optional(self):
        for row in self.rows['Hunt Items']:
            del row['lookFor']
        document, errors, _ = self.build()
        self.assertEqual(errors, [])
        self.assertNotIn('lookFor', document['hunts'][0]['items'][0])

    def test_contract_allows_new_look_for_kinds(self):
        # The published schema is frozen and both apps ignore kinds they don't know.
        document = self.build()[0]
        document['hunts'][0]['items'][0]['lookFor'] = 'acorn'
        self.assertEqual(contract_errors(document), [])

    def test_invalid_look_for(self):
        self.rows['Hunt Items'][0]['lookFor'] = 'dragon'
        self.assertIssue('Invalid lookFor: dragon', 'Hunt Items row 2')
        self.setUp()
        self.item_row('bluebird-house')['lookFor'] = 'flower'
        self.assertIssue('Invalid lookFor: flower', 'Hunt Items row 8')

    def test_invalid_hunt_and_dot_status(self):
        for tab in ('Badges', 'Hunt Dots'):
            with self.subTest(tab=tab):
                self.rows = read_tabs(STARTER)
                self.rows[tab][0]['status'] = ''
                self.assertIssue('Invalid status: ', f'{tab} row 2')

    def test_sheet_number_formatting_of_order_is_accepted(self):
        self.rows['Hunt Items'][0]['order'] = '1.0'
        self.assertEqual(self.build()[1], [])

    def test_invalid_codes(self):
        for code in ('AB0CD', 'ABCD', 'ABCDEF', ''):
            with self.subTest(code=code):
                self.rows = read_tabs(STARTER)
                self.rows['Hunt Dots'][0]['code'] = code
                self.assertIssue(f'Invalid code: {code}', 'Hunt Dots row 2')

    def test_dot_must_match_an_nfc_item_at_that_park(self):
        code = self.rows['Hunt Dots'][0]['code']
        for change in ({'itemKey': 'missing'}, {'itemKey': 'spider-web'},
                       {'itemKey': 'lp-wetland-sign', 'location': 'mill-creek-park'}):
            with self.subTest(change=change):
                self.rows = read_tabs(STARTER)
                self.rows['Hunt Dots'][0].update(change)
                self.assertIssue(f'Dot does not match an NFC item: {code}', 'Hunt Dots row 2')

    def test_active_hunt_needs_an_active_dot_per_nfc_item(self):
        self.rows['Hunt Dots'] = [r for r in self.rows['Hunt Dots'] if r['itemKey'] != 'lp-wetland-sign']
        issue = 'No active dot for lp-wetland-sign at lions-pride-park'
        _, errors, warnings = self.build()
        self.assertEqual((errors, warnings), ([], [issue]))
        self.activate()
        self.assertIssue(issue, 'Hunt Items row 10')

    def test_a_badge_needs_items(self):
        self.rows['Badges'].append({'badgeKey': 'birds', 'badgeName': 'Birder', 'location': 'mill-creek-park', 'status': 'Draft'})
        _, errors, warnings = self.build()
        self.assertEqual((errors, warnings), ([], ['No items for badge birds']))
        self.activate(4)
        self.assertIssue('No items for badge birds', 'Badges row 6')

    def test_items_are_assigned_to_badges(self):
        self.rows['Badges'].append({'badgeKey': 'birds', 'badgeName': 'Birder', 'location': 'mill-creek-park', 'status': 'Active'})
        self.item_row('mc-bird-blind')['badges'] = 'mill-creek-park, birds'
        self.item_row('bluebird-house')['badges'] += ',birds'
        data, errors, _ = self.build()
        self.assertEqual((errors, contract_errors(data)), ([], []))
        birds = data['hunts'][-1]
        self.assertEqual((birds['id'], birds['badge'], birds['name']), ('birds', 'Birder', 'Mill Creek Park'))
        self.assertEqual([(i['id'], i['codes']) for i in birds['items']],
                         [('bluebird-house', ['XGKJG']), ('mc-bird-blind', ['Q8THH'])])

    def test_invalid_badge_values(self):
        for tab, field, value, issue in (
            ('Badges', 'badgeKey', 'My Badge', 'Invalid badgeKey: My Badge'), ('Badges', 'badgeName', '', 'Missing badgeName'),
            ('Hunt Items', 'badges', ' , ', 'Missing badges'), ('Hunt Items', 'badges', 'lions-pride-park, nope', 'Unknown badge: nope'),
        ):
            with self.subTest(issue=issue):
                self.rows = read_tabs(STARTER)
                self.rows[tab][0][field] = value
                self.assertIssue(issue, f'{tab} row 2')

    def test_draft_items_and_dots_only_reach_draft_hunts(self):
        self.activate()
        self.item_row('spider-web')['status'] = 'Draft'
        self.rows['Hunt Dots'].append({'code': 'ZZZZZ', 'itemKey': 'bluebird-house',
                                       'location': 'lions-pride-park', 'status': 'Draft'})
        self.rows['Hunt Dots'].append({'code': 'YYYYY', 'itemKey': 'bluebird-house',
                                       'location': 'lower-nike-park', 'status': 'Draft'})
        data, errors, _ = self.build()
        self.assertEqual(errors, [])
        active, draft = data['hunts'][:2]
        codes = {h['location']: next(i for i in h['items'] if i['id'] == 'bluebird-house')['codes'] for h in (active, draft)}
        self.assertNotIn('spider-web', [i['id'] for i in active['items']])
        self.assertIn('spider-web', [i['id'] for i in draft['items']])
        self.assertNotIn('ZZZZZ', codes['lions-pride-park'])
        self.assertIn('YYYYY', codes['lower-nike-park'])

    def test_retired_rows_are_never_published(self):
        self.rows['Badges'][3]['status'] = 'Retired'
        self.item_row('spider-web')['status'] = 'Retired'
        data, _, _ = self.build()
        self.assertEqual(len(data['hunts']), 3)
        self.assertNotIn('spider-web', json.dumps(data))

    def test_codes_are_published_uppercase(self):
        code = self.rows['Hunt Dots'][0]['code']
        self.rows['Hunt Dots'][0]['code'] = f' {code.lower()} '
        self.assertIn(code, json.dumps(self.build()[0]))

    def test_items_follow_order(self):
        self.item_row('spider-web')['order'] = '99'
        self.assertEqual(self.build()[0]['hunts'][0]['items'][-1]['id'], 'spider-web')

    def test_contract_rejects_cross_record_mistakes(self):
        data, _, _ = self.build()
        nfc = next(i for i in data['hunts'][0]['items'] if i['type'] == 'nfc')
        photo = data['hunts'][1]['items'][0]
        for change in (lambda d: d['hunts'][1]['items'][0].update(codes=['ZZZZZ']),
                       lambda d: d['hunts'][0]['items'].append(dict(d['hunts'][0]['items'][0])),
                       lambda d: d['hunts'].append(d['hunts'][0]),
                       lambda d: d['hunts'][0]['items'][0].update(extra=1)):
            broken = copy.deepcopy(data)
            change(broken)
            self.assertNotEqual(contract_errors(broken), [])
        self.assertTrue(nfc['codes'] and not photo['codes'])


if __name__ == '__main__':
    unittest.main()
