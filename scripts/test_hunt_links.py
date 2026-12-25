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

    def test_landing_page_offers_both_apps_and_records_nothing(self):
        page = (SERVER/'hunt/t/index.html').read_text()
        self.assertIn('https://apps.apple.com/app/id1532727572', page)
        self.assertIn('https://play.google.com/store/apps/details?id=org.warringtontownship.talkingtrails', page)
        self.assertIn('You found a scavenger hunt dot!', page)
        self.assertNotRegex(page, r'fetch\(|XMLHttpRequest|sendBeacon|localStorage|cookie|innerHTML|<script[^>]+src|<form')
        self.assertIn('^[2-9A-HJKMNP-Z]{5}$', page)


if __name__ == '__main__':
    unittest.main()
