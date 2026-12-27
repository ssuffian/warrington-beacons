import json
import re
import unittest

from hunts import ROOT

SERVER = ROOT/'server'


class HuntLinksTest(unittest.TestCase):
    def test_ios_association_opens_only_hunt_links(self):
        links = json.loads((SERVER/'.well-known/apple-app-site-association').read_text())['applinks']
        self.assertEqual(links['details'], [{'appIDs': ['ZA7MADZY65.org.warringtontownship.lionspride'],
                                             'components': [{'/': '/hunt/t/*'}]}])

    def test_android_association_names_the_play_signed_app(self):
        links = json.loads((SERVER/'.well-known/assetlinks.json').read_text())
        # The Play app signing key, not the upload key: Play re-signs what phones install.
        self.assertEqual(links, [{
            'relation': ['delegate_permission/common.handle_all_urls'],
            'target': {
                'namespace': 'android_app',
                'package_name': 'org.warringtontownship.talkingtrails',
                'sha256_cert_fingerprints': [
                    '1E:F7:30:A9:43:BA:E3:29:A3:A7:9A:90:67:A5:68:1B:'
                    '6E:79:1E:3D:55:20:E0:08:1D:BE:8F:4D:E0:7E:ED:98',
                    # Play's post-quantum key, which Android 17 treats as the current signer.
                    '85:FB:06:1C:A0:6C:E4:0B:F2:92:A0:EA:CF:55:BE:4F:'
                    '5F:67:43:5C:F9:1A:D0:1C:F3:02:F2:5E:E1:8B:4C:92'],
            },
        }])

    def test_landing_page_offers_both_apps_and_records_nothing(self):
        page = (SERVER/'hunt/t/index.html').read_text()
        self.assertIn('https://apps.apple.com/app/id1532727572', page)
        self.assertIn('https://play.google.com/store/apps/details?id=org.warringtontownship.talkingtrails', page)
        self.assertIn('You found a scavenger hunt dot!', page)
        self.assertNotRegex(page, r'fetch\(|XMLHttpRequest|sendBeacon|localStorage|cookie|innerHTML|<script[^>]+src|<form')
        self.assertIn('^[2-9A-HJKMNP-Z]{5}$', page)


if __name__ == '__main__':
    unittest.main()
