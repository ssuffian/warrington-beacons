from datetime import datetime, timezone
import unittest

from build_data_status import render_next_check
from sheet_checkpoint import checkpoint, matches


class SheetCheckpointTest(unittest.TestCase):
    def test_only_completed_validations_can_skip(self):
        hashes = {"beacons": "before", "trails": "same"}
        report = {"sheetTabs": hashes, "problems": [], "matchesPublished": True}
        self.assertTrue(matches(checkpoint(report, "main"), "main", hashes))
        self.assertFalse(matches(checkpoint(report, "main"), "next", hashes))
        self.assertFalse(matches(checkpoint(report, "main"), "main", dict(hashes, beacons="edited")))

        report["matchesPublished"] = False
        self.assertFalse(matches(checkpoint(report, "main"), "main", hashes))

        report["problems"] = [{"stage": "Sheet/KML"}]
        self.assertTrue(matches(checkpoint(report, "main"), "main", hashes))
        report["problems"].append({"stage": "Input/runtime"})
        self.assertFalse(matches(checkpoint(report, "main"), "main", hashes))
        self.assertFalse(matches(checkpoint(None, "main"), "main", hashes))

    def test_schedule_crosses_hour_and_utc_day_boundaries(self):
        def render_at(hour, minute):
            return render_next_check(datetime(2026, 12, 8, hour, minute, tzinfo=timezone.utc))

        self.assertIn('2026-12-08T08:53:00-05:00', render_at(13, 24))
        self.assertIn('2026-12-08T09:23:00-05:00', render_at(13, 53))
        self.assertIn('2026-12-08T19:23:00-05:00', render_at(23, 54))


if __name__ == "__main__":
    unittest.main()
