# Park scavenger hunt: design

Status: draft for Steve's approval. Items marked **(call)** are the author's
choices, not requests from Steve.

## Intent

Give visitors a reason to explore four Warrington parks: find 10 things at one
park and earn the **Warrington Environmental Open Spacer** certificate, shown as
a badge in the app. It belongs in the existing Talking Trails iPhone and Android
apps, with its content managed in the master Google Sheet like beacon info.

## Goals

- Hunts at Lions Pride Park, Lower Nike Park, Mill Creek Park, Weisel Preserve.
- Ten items per park: seven shared, three specific to the park.
- Photo items and NFC-dot items.
- A certificate badge with the visitor's name, kept on the phone.
- Sheet editors can change hunts without GitHub access or an app release.

## Non-goals

Accounts, uploads, leaderboards, staff verification, photo recognition, prizes,
syncing between phones, printing or sharing the certificate, a web version of
the hunt, and new map stops or beacons for the hunt locations.

## Anti-goals

- Names, photos or progress leaving the phone through the app.
- A hunt mistake in the Sheet blocking trail data, or the reverse.
- A hunt that stops working where there is no signal.

## Approaches

1. **Native in both apps, content from the website (picked).** Content changes
   need no release. Costs one more data file. Steve added that content must come
   from the master Sheet, as beacon info does.
2. Native with a built-in list. Simpler, but every wording change needs two
   store releases.
3. Web page. One build, but browsers can clear saved progress and badges.

## Content (starting rows)

"Park" blank means the item appears in all four hunts.

| Park | Item | Type |
|---|---|---|
| | Find a spider web and take its picture. No spiders necessary. | photo |
| | Find a spring flower in bloom. Take a picture. | photo |
| | Find an invasive plant. Take a picture. | photo |
| | Find three different types of leaves. Take a picture of them together. | photo |
| | Find 2 pieces of litter. Take a picture of you disposing of them properly. | photo |
| | Find two interesting shaped natural objects, such as rocks, pinecones, or acorns. Take a picture. | photo |
| | Find and tag the NFC dot at a Blue Bird House | nfc |
| Lions Pride | Find and tag the NFC dot at the Purple Martin Gourd House | nfc |
| Lions Pride | Find and tag the NFC dot at the Wetland sign | nfc |
| Lions Pride | Find and tag the NFC dot at a Pollinator Garden | nfc |
| Lower Nike | Find and tag the NFC dot at the Bird Blind | nfc |
| Lower Nike | Find and tag the NFC dot at the Chimney Swift Tower | nfc |
| Lower Nike | Find and tag the NFC dot at a Pollinator Garden | nfc |
| Mill Creek | Find an eroding or healthy stream bank. Take a picture. | photo (call: source gave no action) |
| Mill Creek | Find and tag the NFC dot at the Bird Blind | nfc |
| Mill Creek | Find and tag the NFC dot at the Bat House | nfc |
| Weisel | Find and take a picture of a Kestrel House | photo |
| Weisel | Find and tag the NFC dot at the Wetland sign | nfc |
| Weisel | Find and tag the NFC dot at a Pollinator Garden | nfc |

"Take a picture" on the natural-objects item is a **(call)**; the source gave no
action. "Kestral" is corrected to "Kestrel". The spring-flower item can only be
finished in season; editors can reword it in the Sheet at any time.

## Visitor experience

- **Entry (call):** a "Scavenger Hunt" card at the top of the Tours screen in
  both apps. Android already has five bottom tabs, so no new tab.
- **Flow:** choose a park → "What should we call you?" (asked once, editable) →
  checklist → badge.

```
 Lions Pride Park              6 of 10
 [x] Spider web                 (photo)
 [ ] Spring flower in bloom     Take photo
 [ ] Blue Bird House            Tap NFC dot
 ...
```

- **Photo items:** take a photo or choose one from the phone (call). Any photo
  completes the item; it is the honor system. It can be retaken or removed.
- **NFC items:** hold the phone to the dot. The app opens the right park and
  checks the item off. "Enter code" accepts the short code printed beside the
  dot, for phones without NFC or with it switched off (call).
- **Progress is per park (call):** a spider web at Weisel does not count at Mill
  Creek. All four hunts can be in progress, and each earns its own badge.
- **Tapping a dot before starting:** starts that park's hunt, asks for a name if
  none is saved, then credits the tap.
- **Badge:** certificate title, visitor's name, park and completion date.
  Earned badges appear on the hunt screen. A badge is permanent: later Sheet
  edits, or removing a photo, do not revoke it (call).
- **Start over:** clears one park's progress and photos after confirmation;
  badges stay unless "Delete all hunt data" is used (call).
- **Accessibility:** VoiceOver/TalkBack labels and state on every item, Dynamic
  Type/font scaling, and no information by color alone, matching current screens.

## NFC dots

- Each dot holds one web link:
  `https://trails.warringtoneac.org/hunt/t/?c=CODE`.
- `CODE` is five characters from an unambiguous set (no 0/O/1/I/L), unique
  across all parks, not case sensitive. One item may list several codes, for
  example when a park has several bluebird houses.
- The link is the only thing on the dot, so dots never need rewriting when hunt
  wording changes.
- **iPhone:** Associated Domains universal link plus
  `server/.well-known/apple-app-site-association`. iPhones that run iOS 17 read
  dots in the background, so no in-app scanner or NFC entitlement is needed.
- **Android:** support both dispatch paths on `MainActivity`, for cold start and
  `onNewIntent`: an `NDEF_DISCOVERED` filter for older versions, and verified
  App Links (`ACTION_VIEW`, `autoVerify`) for Android 16 and later. App Links
  need `server/.well-known/assetlinks.json` with the SHA-256 fingerprint of the
  **Play app signing** certificate from Play Console, not the local upload key.
- **Extra tap (call):** iPhones, and newer Android versions, show a notification
  that the visitor taps to open the app. On-screen instructions say so. There is
  no in-app scanner; adding one would need NFC permissions in both apps.
- **App not installed:** `server/hunt/t/index.html` explains the hunt and links
  to both stores. It does not record anything.
- Unknown code: "This dot isn't part of a current hunt", never a crash.

## Data and publishing

- **Two new Sheet tabs.** `Hunts`: `location` (existing Locations id), `status`.
  `Hunt Items`: `itemKey` (stable, never reused), `location` (blank = all),
  `order`, `title`, `instructions`, `type` (`photo`/`nfc`), `status`. NFC codes
  belong to an item at a park, so a third tab, `Hunt Dots`, has `code`,
  `itemKey`, `location`, `status`.
  Statuses follow the existing Draft / Active / Retired values.
- **Draft hunts (call):** published with their status but not listed in the app.
  The Tours card is hidden until at least one hunt is Active. Tapping a dot or
  opening a hunt link for a Draft hunt opens it labelled "Preview", so staff can
  test real dots in the released app and store reviewers can be given a link.
  Draft items and dots work in Preview only. A preview earns no permanent badge.
  Retired hunts are not published.
- **Separate contract (call):** `server/api/hunt/v1/hunts.json` with its own
  immutable `schema.json`. The v5 schema is frozen, and a v6 would stop data
  updates for v5 apps and prompt everyone to update.
- **Same publisher:** the 15-minute Publish trail data workflow also validates
  and publishes the hunt file, as an independent step. Either file can publish
  while the other is blocked.
- **Validation:** known locations, unique keys and codes, required text, valid
  type and status, each active NFC item has at least one active dot at each
  active park it applies to, and dots reference NFC items. A park not totalling
  10 items is a warning, not an error (call); the app shows "n of total".
- The fetcher must check each tab's headers: Google's CSV endpoint can return a
  different tab when the named one does not exist.
- The status page lists hunt errors in its live validation view.
- **Apps:** fetch at launch like trail data, save the last good copy, and bundle
  the release-time copy so a first launch without signal still works.

## On-phone storage and privacy

- Name, progress and badges in app-private storage, keyed by location and
  `itemKey`. Photos are downsized copies in app-private storage and are not
  added to the visitor's photo library (call).
- Exclude all hunt data from iCloud and Google backups, so it stays on the phone
  as requested (call). Badges therefore do not move to a replacement phone.
- iOS adds a camera usage description. Android uses the system camera and photo
  picker, so it needs no camera or storage permission.
- Update `privacy.html` before release: camera, name, photos, NFC, all local.
  Review the store privacy answers; nothing is collected.

## Testing

- Python tests for generation, each validation rule and publishing independence.
- Unit tests on both platforms for progress, code matching, badge permanence and
  retired items. UI check of the full flow in simulator and emulator.
- A debug way to inject a hunt link, like the fake-beacon scripts.
- Physical-device check with a real written dot on an iPhone, an Android 16+
  phone and an older Android phone, app closed and app open. Simulators cannot prove NFC works.
- Confirm the exported IPA really contains the Associated Domains entitlement:
  the release flow archives unsigned, then signs during export.

## Rollout

1. Publish the schema, tabs, hunt file, both link-association files, and landing page.
2. Release both apps through the existing workflows, updating
   `server/api/app-builds.json`. Store uploads need Steve's go-ahead.
3. Write, label and install the dots. Do not lock a dot until it has been tested.
   Hunts stay Draft in the Sheet until their dots are up.

Needs a person: the Play app signing fingerprint, adding the tabs to the live Sheet, buying, writing and placing
dots, and the physical-device checks.

## Left to the builder

Screen styling within each app's current look, file and class names, storage
format, image size, badge artwork, and how the validator code is organised.

## Changes agreed during the build (2026-12-25)

These replace the matching parts above.

- The `Hunts` tab is now `Badges` (`badgeKey`, `badgeName`, `location`, `status`): badge names
  come from the Sheet, and each item lists the badges it counts toward. Badges may have any
  number of items, and a park may have several. The badge icon stays built into the apps.
- Opening an earned badge shows its photos and dates so someone can verify it. The badge keeps
  its own copies, which "Start over" does not remove.
- An optional `lookFor` column lets the phone question an unlikely photo. It never refuses one.
- A tapped dot opens its hunt over the current screen, so a tour in progress is not lost.
- Both apps check for new hunts whenever they come to the front. A Draft hunt is only opened
  after checking online that it has not gone live; offline, the visitor is asked to try the
  dot again with a connection.

## Changes after the first phone test (2026-12-27)

These replace the matching parts above.

- No visitor name. Badges stay on the phone, so there is nothing to tell apart.
- Hunts have their own `Hunt` tab instead of a card in Trail Tours. It shows only while a
  hunt is Active or something is saved on the phone. About moved into Settings to make room.
- A hunt lists its items under "Take a photo" and "Find the dot". Typing a code is one
  fallback link under the dots: "Dot not scanning? Type its code."
- A code typed in one park's hunt that belongs to another park is not counted straight away.
  The app says whose it is and offers "Count it" or "Type it again". A Draft hunt is never offered: its
  code "isn't part of a current hunt" unless typed in that draft. Badges at the same park
  still share finds, and a tapped dot still counts at once, since the visitor is standing there.
- A photo taken with the camera away from the park gets the "Use this photo?" question, combined
  with the recognition question when both apply. It never refuses a photo, and never asks for
  location permission; without precise location there is no check.
