import csv
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import xml.etree.ElementTree as ET

from check_trail_data import check_snapshot, send_failure_email, write_report
from master_sheet import ROOT, KNS, canonical_trail_id


LEGACY_VERSIONS = ("v2", "v3")


class TrailDataCheckTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.directory = Path(self.temp.name)
        self.source = self.directory/'sheet'
        self.source.mkdir()
        self.output = self.directory/'check'
        self.output.mkdir()
        self.data = json.loads((ROOT/'scripts/fixtures/master-tour-stops.json').read_text())
        ids = {canonical_trail_id(row['id']) for row in self.data['Trails']}
        tree = ET.parse(ROOT/'server/talking-trails.kml')
        for parent in tree.getroot().iter():
            for point in list(parent):
                if point.tag != '{'+KNS['k']+'}Placemark' or point.find('k:Point', KNS) is not None:
                    continue
                trail = point.findtext('k:ExtendedData/k:Data[@name="trailId"]/k:value', '', KNS)
                if trail and canonical_trail_id(trail) not in ids:
                    parent.remove(point)
        self.kml = self.directory/'map.kml'
        tree.write(self.kml)

    def save_source(self):
        for tab, rows in self.data.items():
            if tab not in ('Beacons', 'Locations', 'Trails', 'Stop Content'):
                continue
            fields = list(dict.fromkeys(key for row in rows for key in row))
            with (self.source/(tab+'.csv')).open('w') as stream:
                writer = csv.DictWriter(stream, fieldnames=fields)
                writer.writeheader()
                writer.writerows(rows)

    def test_current_contracts_pass_without_changing_published_data(self):
        self.save_source()
        files = [ROOT/'server/api'/version/'trails.json' for version in ('v2', 'v3')]
        before = [p.read_bytes() for p in files]
        problems = check_snapshot(self.source, self.kml, self.output, LEGACY_VERSIONS)
        self.assertEqual(problems, [])
        self.assertTrue((self.output/'v2/candidate.json').exists())
        self.assertTrue((self.output/'v3/candidate.json').exists())
        self.assertEqual(before, [p.read_bytes() for p in files])

    def test_editor_errors_show_row_value_and_fix_for_both_versions(self):
        stop_keys = {r['recordKey'] for r in self.data['Stop Content']}
        row = next(r for r in self.data['Beacons'] if r['recordKey'] not in stop_keys)
        row_number = self.data['Beacons'].index(row)+2
        row['reviewStatus'] = ''
        row['appStatus'] = ''
        self.save_source()
        problems = check_snapshot(self.source, self.kml, self.output, LEGACY_VERSIONS)
        self.assertEqual(len(problems), 4)
        text = write_report(self.output, problems)
        self.assertIn('2 distinct problem(s)', text)
        self.assertIn(f'Beacons row {row_number}', text)
        self.assertIn("App Inclusion = ''", text)
        self.assertIn('Select Draft, Active or Retired', text)
        self.assertIn('(v2, v3; Sheet/KML)', text)
        self.assertFalse((self.output/'v3/candidate.json').exists())

    def test_report_states_whether_published_data_changed(self):
        self.assertIn('Published data: changed.', write_report(self.output, [], matches_published=False))
        self.assertIn('Published data: unchanged.', write_report(self.output, [], matches_published=True))
        self.assertNotIn('Published data:', write_report(self.output, [{'version': 'v5', 'stage': 'Sheet/KML',
                         'record': 'Beacons row 2', 'issue': 'Bad Minor', 'source': ''}]))

    def test_schema_errors_keep_the_json_path_and_version(self):
        self.save_source()
        with patch('check_trail_data.candidate_issues', return_value=[('$.landmarks[0].name: 4 is not of type string', True)]):
            problems = check_snapshot(self.source, self.kml, self.output, LEGACY_VERSIONS)
        self.assertEqual({p['version'] for p in problems}, {'v2', 'v3'})
        self.assertTrue(all(p['stage'] == 'App update required' for p in problems))
        self.assertIn('$.landmarks[0].name', write_report(self.output, problems))

    def test_email_requires_configuration_and_sends_report_over_tls(self):
        self.assertIn('Email not configured', send_failure_email('report', {}))
        env = dict(SMTP_HOST='smtp.example.com', SMTP_USERNAME='user', SMTP_PASSWORD='secret',
                   EMAIL_FROM='sender@example.com', EMAIL_TO='recipient@example.com')
        with patch('check_trail_data.smtplib.SMTP_SSL') as transport:
            self.assertEqual(send_failure_email('Detailed failure report', env), 'Failure email sent.')
        smtp = transport.return_value.__enter__.return_value
        smtp.login.assert_called_once_with('user', 'secret')
        message = smtp.send_message.call_args.args[0]
        self.assertEqual(message['To'], 'recipient@example.com')
        self.assertIn('Detailed failure report', message.get_content())


if __name__ == '__main__':
    unittest.main()
