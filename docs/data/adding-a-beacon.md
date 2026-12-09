# Register a beacon in the spreadsheet

Warrington Talking Trails | November 15, 2026

## 1. Complete the Beacons row

Open the [master Sheet](https://docs.google.com/spreadsheets/d/1Pl3uBhqcJbEpxifa4ko2-RpFK4rOT44P/edit?usp=sharing)
and select **Beacons**. Search for the sign. Update its row, or add one for a new
sign. Keep all fields for one sign on one row.

**Worked example: Bees.** These values match the current committed v3 app data.
The IDs below belong to the existing Bees sign. Allocate unique IDs for a new sign.

![Bees registration on one row](../../outputs/guides/beacon-registration-assets/bees-row.png)

*Beacons tab, compact workbook view. All six fields belong to the same row.*

- **name:** `Bees`
- **recordKey:** `LP-15`. This permanent place ID also identifies the KML map point.
- **location:** `lions-pride-park`, copied from Locations.
- **Major:** `17` in the revised workbook. Enter the Major broadcast by the
  beacon as a whole number from 0 to 65535. Leave it blank for a place without
  hardware.
- **Minor:** `2005`, the number assigned to this sign's hardware. For new hardware,
  use an unused integer from 0 to 65535. Check all locations, Draft and Retired
  rows. Leave blank for a place without hardware.
- **App Inclusion:** `Active` for a completed sign. Use `Draft` during preparation.
- **Status:** `Working`, based on the hardware check.
- **beaconPlacement:** `near wetland on pole`
- **category:** `PointOfInterest`
- **reviewStatus:** `Approved` after review. Use `Needs Review` during editing.

**description:** Learn why bees are important to the environment and how we can help them thrive.

**longDescription:** Bees are insects known as pollinators. Western honeybees are well known for producing honey and pollinating flowers, fruits, and vegetables. Most crops require insect pollination to produce seeds. Bees live in colonies, also known as hives, where they reproduce and store honey for winter. Honeybees fly quickly and beat their wings around 200 times per second. Unfortunately, bee populations are declining because of viruses, climate change, decreasing crop diversity, and habitat loss. Reducing pesticide use and the effects of climate change can help these important pollinators recover. You can also help by planting native shrubs and flowers in your yard.

**imagePath:** [https://trails.warringtoneac.org/lions-pride-park/images/bees.jpg](https://trails.warringtoneac.org/lions-pride-park/images/bees.jpg)

**imageAlt:** Honey bee gathering pollen from a yellow flower

Leave `isOpen`, `trailDistanceDescription` and `purchaseCount` blank for this
example. For a new sign, choose an image from the
[image library](https://trails.warringtoneac.org/images/) and confirm that the
KML point has the same recordKey and the correct position.

## 2. Add the tour entry and publish

Open **Stop Content**. The Bees sign is stop 2 on the Green Trail.

![Bees tour entry](../../outputs/guides/beacon-registration-assets/bees-tour.png)

*Stop Content tab. The KML recordKey matches LP-15 in Beacons.*

Use these values in the same Stop Content row:

- **Trail ID:** `green-trail`
- **KML recordKey:** `LP-15`
- **Stop Order:** `2`
- **Forward Distance:** `50 feet`
- **Forward Instructions:** Another 50 feet along the trail takes you to an
  information sign about insects.
- **Reverse Distance:** `50 feet`
- **Reverse Instructions:** Another 50 feet along the trail takes you to an
  information sign about the Rain Garden.

For another sign, copy its Trail ID from Trails and its recordKey from Beacons.
Number tour stops consecutively from 1. When inserting a stop, renumber later
stops and update neighboring directions. A sign on several tours needs one row
per tour. A standalone sign needs only its Beacons row.

**Review in the Sheet.** Check the IDs, text, image, placement and tour order.
Set completed rows to Approved. Set ready signs to Active. Every Beacons row,
including Draft and Retired rows, requires approval for release validation.

**Publish through GitHub Actions**

1. Commit any new KML points and image files to the repository. Save the final
   edits in the shared Sheet.
2. The scheduled release publishes changed v4 data after it passes
   validation. For an earlier attempt, open **GitHub > Actions > Prepare
   trail data release > Run workflow**, select API version **v4**, and
   select **Publish immediately**. Leave that option off to review a PR
   before publishing.
3. Check [App data changes](https://trails.warringtoneac.org/data-status/) for
   validation errors or the latest published changes.
4. Confirm **Deploy server files to Pages** succeeds. The apps download the
   published data from their pinned API endpoint. Builds that support
   per-beacon Majors use `/api/v4/trails.json`.
5. Reopen both apps with network access. Check that Bees appears with the
   expected image and content, and is stop 2 on the Green Trail.

**Scheduled check:** [Check trail data](daily-data-check.md) validates the Sheet
and can email failures once configured.

See [Master Sheet workflow](master-sheet.md) for validation commands.
