import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZipFile

import build_publishing_attempt
from hunts import HUNT_TABS, ROOT


class StatusHuntsTest(unittest.TestCase):
    """Run the packaged validator the way the browser does."""

    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()/'validator'
        bundle = Path(temp.name).resolve()/'validator.zip'
        subprocess.run([sys.executable, str(ROOT/'scripts/package_status_validator.py'), str(bundle)], check=True)
        with ZipFile(bundle) as archive:
            archive.extractall(self.root)
        self.sheet = self.root/'sheet'
        self.sheet.mkdir()
        shutil.copytree(ROOT/'scripts/fixtures/hunts', self.sheet, dirs_exist_ok=True)

    def result(self):
        # A trail tab error is expected here: only hunt results are under test
        # unless a trail Sheet is supplied.
        code = ('import sys; sys.path.insert(0, "scripts")\n'
                'from status_validation import LiveCheck\n'
                'check = LiveCheck(); print(check.needs_contract); print(check.result())')
        output = subprocess.run([sys.executable, '-c', code], cwd=self.root, capture_output=True, text=True)
        self.assertEqual(output.returncode, 0, output.stderr)
        needs_contract, result = output.stdout.split('\n', 1)
        return needs_contract == 'True', json.loads(result)

    def test_hunts_pass_while_trail_data_has_errors(self):
        needs_contract, result = self.result()
        self.assertTrue(result['errors'])
        self.assertTrue(needs_contract)
        self.assertEqual(result['hunts']['status'], 'PASSED')

    def test_hunt_mistake_stays_out_of_trail_errors(self):
        _, before = self.result()
        path = self.sheet/'Hunt Dots.csv'
        rows = path.read_text().splitlines()
        rows[1] = 'bad' + rows[1][5:]
        path.write_text('\n'.join(rows))
        needs_contract, result = self.result()
        self.assertFalse(needs_contract)
        self.assertEqual(result['errors'], before['errors'])
        self.assertEqual(result['hunts']['status'], 'FAILED')
        self.assertEqual(result['hunts']['errors'][0], {'message': 'Invalid code: bad', 'source': 'Hunt Dots row 2'})

    def test_missing_tabs_are_not_an_error(self):
        # Missing tabs are an error once a hunt is live, so start from none published.
        (self.root/'server/api/hunt/v1/hunts.json').write_text('{"hunts": []}')
        for tab in HUNT_TABS:
            (self.sheet/f'{tab}.csv').write_text('"topic","guidance"\n"Start here","x"\n')
        hunts = self.result()[1]['hunts']
        self.assertEqual((hunts['status'], hunts['errors']), ('NOT_SET_UP', []))

    def test_failed_hunt_download_is_unavailable(self):
        (self.sheet/'Badges.csv').unlink()
        self.assertEqual(self.result()[1]['hunts']['status'], 'UNAVAILABLE')

    def test_trail_outcome_ignores_a_failed_hunts_job(self):
        def api(endpoint, **_):
            if endpoint.endswith('/jobs'):
                return {'jobs': [{'name': 'publish', 'conclusion': 'success'}, {'name': 'hunts', 'conclusion': 'failure'}]}
            return {'workflow_runs': [{'id': 1, 'html_url': 'x', 'run_started_at': 'x',
                                       'status': 'completed', 'conclusion': 'failure'}]}
        with patch.object(build_publishing_attempt, 'api', api), \
             patch.object(build_publishing_attempt, 'validation_report', lambda *_: {'matchesPublished': True}):
            self.assertEqual(build_publishing_attempt.latest_attempt('r', 'main')['outcome'], 'noChanges')


if __name__ == '__main__':
    unittest.main()
