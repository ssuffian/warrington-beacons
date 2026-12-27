import csv
import json
from pathlib import Path
import shutil
import tempfile
import unittest
from unittest.mock import patch
from urllib.error import URLError

import check_hunts
from fetch_master_sheet import TABS, tab_urls
from hunts import HUNT_API, HUNT_TABS, ROOT

PUBLISHED = HUNT_API/'hunts.json'


class CheckHuntsTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.source, self.output = Path(temp.name)/'sheet', Path(temp.name)/'out'
        shutil.copytree(ROOT/'scripts/fixtures/hunts', self.source)
        # Compare with the starter rows, not live data the publisher may have changed.
        self.published = Path(temp.name)/'published.json'
        self.published.write_text(json.dumps(check_hunts.check(self.source, PUBLISHED)['candidate']))

    def edit(self, tab, change):
        path = self.source/f'{tab}.csv'
        with path.open(newline='') as stream:
            rows = list(csv.reader(stream))
        change(rows)
        with path.open('w', newline='') as stream:
            csv.writer(stream).writerows(rows)

    def run_main(self, *args):
        with patch('builtins.print'):
            return check_hunts.main(['--output-dir', str(self.output), '--published', str(self.published), *args])

    def report(self):
        return json.loads((self.output/'hunt-report.json').read_text())

    def test_unchanged_rows_pass(self):
        result = check_hunts.check(self.source, self.published)
        self.assertEqual((result['status'], result['changed']), ('PASSED', False))

    def test_edited_title_is_a_change(self):
        self.edit('Hunt Items', lambda rows: rows[1].__setitem__(3, 'A web'))
        self.assertEqual(self.run_main('--source', str(self.source)), 0)
        self.assertTrue(self.report()['changed'])
        self.assertIn('A web', (self.output/'hunts.json').read_text())

    def test_mistake_publishes_nothing_and_clears_an_earlier_candidate(self):
        self.run_main('--source', str(self.source))
        self.assertTrue((self.output/'hunts.json').exists())
        self.edit('Hunt Dots', lambda rows: rows[1].__setitem__(0, 'bad'))
        self.assertEqual(self.run_main('--source', str(self.source)), 0)
        self.assertEqual(self.report()['status'], 'FAILED')
        self.assertEqual(self.report()['problems'][0]['source'], 'Hunt Dots row 2')
        self.assertFalse((self.output/'hunts.json').exists())

    def test_guide_tab_means_not_set_up(self):
        for tab in HUNT_TABS:
            (self.source/f'{tab}.csv').write_text('"topic","guidance"\n"Start here","x"\n')
        self.assertEqual(self.run_main('--source', str(self.source)), 0)
        self.assertEqual(self.report()['status'], 'NOT_SET_UP')
        self.assertFalse((self.output/'hunts.json').exists())

    def test_removing_tabs_from_a_live_sheet_is_a_failure(self):
        document = json.loads(self.published.read_text())
        document['hunts'][0]['status'] = 'Active'
        self.published.write_text(json.dumps(document))
        (self.source/'Badges.csv').write_text('"topic","guidance"\n"Start here","x"\n')
        self.assertEqual(check_hunts.check(self.source, self.published)['status'], 'FAILED')

    def test_download_error_exits_2(self):
        with patch('check_hunts.urlopen', side_effect=URLError('offline')):
            self.assertEqual(self.run_main(), 2)
        self.assertFalse((self.output/'hunts.json').exists())

    def test_trail_tabs_are_unchanged(self):
        self.assertEqual(TABS, ('Beacons', 'Locations', 'Trails', 'Stop Content'))
        self.assertEqual(set(tab_urls('x')), set(TABS))
        self.assertTrue(tab_urls('x', HUNT_TABS)['Hunt Items'].endswith('sheet=Hunt%20Items'))


if __name__ == '__main__':
    unittest.main()
