# Park Scavenger Hunt Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a 10-item scavenger hunt per park, with photo and NFC items and an on-phone certificate badge, to both Talking Trails apps, managed from the master Sheet.

**Architecture:** Three Sheet tabs generate a separate `server/api/hunt/v1/hunts.json`, published independently of trail data. Each app has a small pure hunt core (data, link parsing, progress rules), a file-backed store, and screens reached from Tours. NFC dots hold a web link that opens the app.

**Tech Stack:** Python 3 + jsonschema, GitHub Actions, SwiftUI (iOS 17+), Kotlin/Compose/Hilt/Retrofit (minSdk 31, targetSdk 36). No new app dependencies.

**Spec:** `docs/superpowers/specs/2026-12-25-scavenger-hunt-design.md`

## Global Constraints

- Work in `.claude/worktrees/scavenger-hunt` on branch `scavenger-hunt`. Follow `AGENTS.md`. Do not touch the main checkout.
- Do not push, open a PR, upload a build, or edit the live Sheet without Steve's go-ahead.
- Never edit `server/api/v*/`, `server/api/versions.json` or the trail generator's output.
- Hunt trouble never blocks trail data, and trail trouble never blocks hunts.
- Name, photos, progress and badges never leave the phone and are excluded from backups.
- Certificate title, exactly: `Warrington Environmental Open Spacer`. Name prompt, exactly: `What should we call you?`
- Dot link, exactly: `https://trails.warringtoneac.org/hunt/t/?c=CODE`. Codes match `^[2-9A-HJKMNP-Z]{5}$`.
- Every control has a VoiceOver/TalkBack label and state; text scales; state is never shown by color alone.

## Review Focus

1. A dot opens the app before the welcome screen is dismissed or data has loaded: the tap is kept, then credited. (Tasks 5, 6, 7, 8)
2. Android closes the app while the camera is open: the returned photo still completes the right item. (Task 6)
3. The progress file is corrupt, or a photo cannot be saved: the app opens normally; the item is not checked; a message appears. (Tasks 5, 7)
4. A visitor types a code in lowercase, with spaces, or pastes the whole link: it is accepted. (Tasks 5, 7)
5. The same dot is tapped twice: "Already found", and the original date stays. (Tasks 5, 7)

## Shared behavior (both apps)

`hunts.json`:

```json
{"hunts": [{"location": "weisel-preserve", "name": "Weisel Preserve", "status": "Draft",
  "items": [{"id": "spider-web", "title": "Spider web", "instructions": "…", "type": "photo", "codes": []}]}]}
```

- **Progress key:** the location id for Active hunts; `preview.` + location id for Draft hunts, so going live starts clean.
- **Listing:** only Active hunts are listed. The Tours card shows if there is an Active hunt or an earned badge. A Draft hunt opens only by code, labelled `Preview`, and never earns a badge.
- **Completion:** an Active hunt is complete when it has items and every current item is completed. Check after each completion and each time a hunt opens. A badge stores location, park name and date; it displays the current saved name. It is never removed except by "Delete all hunt data".
- **Name:** trimmed, 1–40 characters.
- **Messages:** unknown code `This dot isn't part of a current hunt.`; repeat `Already found`; photo failure `We couldn't save that photo. Please try again.`
- **Data order:** network, last good copy, bundled copy.

---

### Task 1: Hunt generator, contract and starter rows

**Files:**
- Create: `scripts/hunts.py`, `scripts/test_hunts.py`
- Create: `scripts/fixtures/hunts/{Hunts,Hunt Items,Hunt Dots}.csv`
- Create: `server/api/hunt/v1/schema.json`, `server/api/hunt/v1/hunts.json`

**Interfaces:**
- Produces: `HUNT_TABS: dict[str, tuple[str, ...]]` (tab → required headers); `tabs_present(rows: dict) -> bool`; `build_hunts(rows: dict, locations: list[dict]) -> tuple[dict, list[dict], list[str]]` returning candidate, errors (`{"record", "issue", "source"}`) and warnings; `read_tabs(directory: Path) -> dict`; `contract_errors(document: dict) -> list[str]`; CLI `python3 scripts/hunts.py --check FILE`.

Headers: `Hunts`: `location,status`. `Hunt Items`: `itemKey,location,order,title,instructions,type,status`. `Hunt Dots`: `code,itemKey,location,status`. Blank `location` on an item means every hunt.

- [ ] **Step 1: Create the starter CSVs.** Hunts: `lions-pride-park`, `lower-nike-park`, `mill-creek-park`, `weisel-preserve`, all `Draft`. All items and dots `Active`. Instructions are the "Item" wording in the spec's content table, verbatim. Keys, titles and order:

| order | itemKey | title | location | type |
|---|---|---|---|---|
| 1 | spider-web | Spider web | | photo |
| 2 | spring-flower | Spring flower in bloom | | photo |
| 3 | invasive-plant | Invasive plant | | photo |
| 4 | three-leaves | Three types of leaves | | photo |
| 5 | litter | 2 pieces of litter | | photo |
| 6 | natural-objects | Two interesting natural objects | | photo |
| 7 | bluebird-house | Blue Bird House | | nfc |
| 8 | lp-purple-martin | Purple Martin Gourd House | lions-pride-park | nfc |
| 9 | lp-wetland-sign | Wetland sign | lions-pride-park | nfc |
| 10 | lp-pollinator-garden | Pollinator Garden | lions-pride-park | nfc |
| 8 | ln-bird-blind | Bird Blind | lower-nike-park | nfc |
| 9 | ln-chimney-swift | Chimney Swift Tower | lower-nike-park | nfc |
| 10 | ln-pollinator-garden | Pollinator Garden | lower-nike-park | nfc |
| 8 | mc-stream-bank | Stream bank | mill-creek-park | photo |
| 9 | mc-bird-blind | Bird Blind | mill-creek-park | nfc |
| 10 | mc-bat-house | Bat House | mill-creek-park | nfc |
| 8 | wp-kestrel-house | Kestrel House | weisel-preserve | photo |
| 9 | wp-wetland-sign | Wetland sign | weisel-preserve | nfc |
| 10 | wp-pollinator-garden | Pollinator Garden | weisel-preserve | nfc |

Generate 14 random codes once with `secrets.choice`: one per park for `bluebird-house`, one for each other NFC item.

- [ ] **Step 2: Write failing tests** in `scripts/test_hunts.py`, loading the starter CSVs in `setUp`:

```python
def test_starter_rows_make_four_ten_item_hunts(self):
    data, errors, warnings = build_hunts(self.rows, LOCATIONS)
    self.assertEqual((errors, warnings), ([], []))
    self.assertEqual([len(h["items"]) for h in data["hunts"]], [10] * 4)
    self.assertEqual(contract_errors(data), [])

def test_missing_tab_is_not_set_up(self):   # Google returns the Guide tab instead
    self.rows["Hunts"] = [{"topic": "Start here", "guidance": "…"}]
    self.assertFalse(tabs_present(self.rows))
```

Add one test per rule, asserting the `issue` text and that `source` names the row (`Hunt Dots row 3`):

| Test change | Expected |
|---|---|
| unknown location in any tab | error `Unknown location: x` |
| duplicate hunt / itemKey / code (case-insensitive) | error `Duplicate …: x` |
| blank title or instructions | error `Missing title` / `Missing instructions` |
| itemKey not `^[a-z0-9]+(-[a-z0-9]+)*$` | error `Invalid itemKey: x` |
| type, status, order invalid | error `Invalid type: x` / `Invalid status: x` / `Invalid order: x` |
| bad code characters or length | error `Invalid code: x` |
| dot points to an unknown or photo item, or a park the item is not in | error `Dot does not match an NFC item: x` |
| Active hunt, Active NFC item, no Active dot | error `No active dot for <itemKey> at <location>` |
| same in a Draft hunt | warning only |
| hunt with 9 items | warning `<name> has 9 items` |
| Active hunt with Draft items and dots | those are left out |
| Draft hunt with Draft items and dots | those are included; Retired never |
| Retired hunt | not in output |
| lowercase code | published uppercase |

- [ ] **Step 3: Run** `cd scripts && python3 -m unittest test_hunts -v`. Expected: import error.
- [ ] **Step 4: Implement `scripts/hunts.py` and the schema.** Items sort by `order`, then sheet row; hunts by sheet row. Schema: Draft 2020-12, `additionalProperties: false`, all fields required, enums `Active|Draft` and `photo|nfc`, code pattern as above. `contract_errors` also rejects duplicate codes and item ids within a hunt, and codes on photo items.
- [ ] **Step 5: Write `hunts.json`** from the starter rows (sorted keys, indent 2, trailing newline), then run the tests and `python3 scripts/hunts.py --check server/api/hunt/v1/hunts.json`. Expected: PASS, exit 0.
- [ ] **Step 6: Commit** `Generate scavenger hunt data from Sheet tabs`.

### Task 2: Publish hunts independently

**Files:**
- Create: `scripts/check_hunts.py`, `scripts/test_check_hunts.py`
- Modify: `scripts/fetch_master_sheet.py` (`tab_urls`), `.github/workflows/publish-trail-data.yml`, `.github/workflows/pages.yml`, `.github/workflows/api-contract.yml`

**Interfaces:**
- Consumes: Task 1.
- Produces: `tab_urls(sheet_id, tabs=TABS)`; `check(source: Path, published: Path) -> dict` with `status` (`PASSED|FAILED|NOT_SET_UP`), `problems`, `warnings`, `changed`, `candidate`; CLI `check_hunts.py --output-dir DIR [--source DIR]` writing `hunt-report.json`, and `hunts.json` only when PASSED. Exit 0 for all three statuses, 2 when the Sheet cannot be downloaded or read.

- [ ] **Step 1: Write failing tests:** unchanged starter rows → PASSED, `changed` False; edited title → `changed` True; bad code → FAILED, no `hunts.json` and any earlier one in the output directory removed; Guide rows → NOT_SET_UP, no `hunts.json`; download error → exit 2. Assert `TABS` is still the original four, because trail validation and the status map rely on it.
- [ ] **Step 2: Run and see them fail,** then implement. Location names come from `server/api/v5/trails.json`.
- [ ] **Step 3: Run** `cd scripts && python3 -m unittest test_check_hunts test_check_trail_data test_master_sheet -v`. Expected: PASS.
- [ ] **Step 4: Edit the publisher.** Put a new `hunts` job after `publish`, with `needs: publish` and `if: ${{ !cancelled() && github.ref_name == github.event.repository.default_branch }}`. It checks out the latest default branch, runs `test_hunts.py`, runs the check, uploads `hunt-report.json` as artifact `hunt-validation`, and, when `hunts.json` was produced and differs, commits only `server/api/hunt/v1/hunts.json` as `Publish scavenger hunt data from the master Sheet`, using the same rebase-retry push and `gh workflow run pages.yml` as the trail step. A separate job keeps the two outcomes independent.
- [ ] **Step 5: Edit the other workflows.** `pages.yml`: add `python3 scripts/hunts.py --check server/api/hunt/v1/hunts.json` to contract validation, and a comment that `upload-pages-artifact` must stay at v3 or explicitly include dotfiles, since v4 drops `.well-known`. `api-contract.yml`: a second loop rejecting edits to an existing `server/api/hunt/v*/schema.json`, without the `versions.json` or app-pin checks.
- [ ] **Step 6: Verify** the live run: `python3 scripts/check_hunts.py --output-dir outputs/hunt-check`. Expected today: `NOT_SET_UP`, exit 0. Parse all three YAML files.
- [ ] **Step 7: Commit** `Publish hunt data independently of trail data`.

### Task 3: Hunt issues on the status page

**Files:**
- Modify: `scripts/status_validation.py`, `scripts/package_status_validator.py`, `scripts/build_data_status.py`, `scripts/status/issues.js`
- Test: `scripts/test_status_hunts.py`

**Interfaces:**
- Consumes: `build_hunts`, `tabs_present`, `contract_errors`, `tab_urls`.
- Produces: `LiveCheck.result()` JSON gains `hunts: {"status", "errors": [{"message","source"}], "warnings": [str], "changed": bool}`. Existing fields keep their meaning.

- [ ] **Step 1: Write failing tests:** a bad hunt code yields `hunts.status == "FAILED"` while top-level `errors` is `[]`; missing hunt tabs yield `NOT_SET_UP` and no errors; a trail error leaves `hunts.status == "PASSED"`; the validator zip contains `scripts/hunts.py` and both hunt JSON files with content.
- [ ] **Step 2: Implement.** The page downloads the hunt tabs too, but a failed hunt download only affects the hunt result. Extend the two row regexes with `Hunts|Hunt Items|Hunt Dots`. Under Live validation add a "Scavenger hunt" block: `Up to date`, `Update coming`, `Fix Sheet issues` with linked rows, or `Hunt tabs not added yet`.
- [ ] **Step 3: Run** all `scripts/test_*.py`, build the page to `outputs/status-check/`, and view it in a browser. Expected: tests PASS; the hunt block shows; trail status is unchanged.
- [ ] **Step 4: Commit** `Show hunt validation on the status page`.

### Task 4: Dot landing page and iPhone link file

**Files:**
- Create: `server/.well-known/apple-app-site-association`, `server/hunt/t/index.html`
- Test: `scripts/test_hunt_links.py`

- [ ] **Step 1: Write failing tests:** the association file is JSON with `appIDs == ["ZA7MADZY65.org.warringtontownship.lionspride"]` and one component `{"/": "/hunt/t/*"}`; the page links to `https://apps.apple.com/app/id1532727572` and `https://play.google.com/store/apps/details?id=org.warringtontownship.talkingtrails`, and has no script that sends or stores data.
- [ ] **Step 2: Implement.** The page matches `support.html` styling. Copy: heading `You found a scavenger hunt dot!`; body `Get the free Warrington Talking Trails app, then tap the dot again.` It shows the code from `?c=` using `textContent`, only when it matches the code pattern, as `Or enter this code in the app: CODE`.
- [ ] **Step 3: Run the tests and commit** `Add the hunt landing page and iOS link association`.

`assetlinks.json` waits for the Play fingerprint: Task 10.

### Task 5: Android hunt core

**Files:** under `android/app/src/main/java/org/warringtontownship/parks/android/`
- Create: `hunt/HuntData.kt`, `hunt/HuntLink.kt`, `hunt/HuntProgress.kt`, `hunt/HuntStore.kt`, `hunt/HuntRepository.kt`, `data/network/HuntApiService.kt`, `android/app/src/main/assets/hunts.json`
- Modify: `di/AppModule.kt`
- Test: `android/app/src/test/java/org/warringtontownship/parks/android/hunt/{HuntLink,HuntProgress,HuntStore,HuntRepository}Test.kt`

**Interfaces:**
- Produces:

```kotlin
data class HuntItem(val id: String, val title: String, val instructions: String, val type: String, val codes: List<String>)
data class Hunt(val location: String, val name: String, val status: String, val items: List<HuntItem>) {
    val isPreview: Boolean; val progressKey: String }
data class HuntData(val hunts: List<Hunt>) { fun find(code: String): Pair<Hunt, HuntItem>? }

object HuntLink { fun parseCode(input: String): String? }   // typed code or full dot link

data class HuntBadge(val location: String, val parkName: String, val earnedAt: String)
data class HuntProgress(val name: String = "", val completed: Map<String, Map<String, String>> = emptyMap(),
                        val badges: List<HuntBadge> = emptyList()) {
    fun complete(hunt: Hunt, itemId: String, now: Instant): HuntProgress   // also awards the badge
    fun uncomplete(hunt: Hunt, itemId: String): HuntProgress
    fun startOver(hunt: Hunt): HuntProgress
    fun refreshBadge(hunt: Hunt, now: Instant): HuntProgress }

class HuntStore(root: File) {   // Hilt provides context.noBackupFilesDir/hunt
    val progress: StateFlow<HuntProgress>
    fun update(change: (HuntProgress) -> HuntProgress)
    fun savePhoto(hunt: Hunt, itemId: String, jpeg: ByteArray): Boolean
    fun photoFile(hunt: Hunt, itemId: String): File?
    fun deletePhotos(hunt: Hunt); fun deletePhoto(hunt: Hunt, itemId: String); fun deleteAll() }

class HuntRepository { suspend fun load(): HuntData }
```

- [ ] **Step 1: Write failing tests.**

```kotlin
@Test fun `accepts typed codes and dot links`() {
    listOf("ab2cd", " AB2 CD ", "AB2-CD", "https://trails.warringtoneac.org/hunt/t/?c=ab2cd")
        .forEach { assertEquals("AB2CD", HuntLink.parseCode(it)) }
    listOf("", "AB2C", "AB0CD", "https://example.com/hunt/t/?c=AB2CD", "https://trails.warringtoneac.org/x?c=AB2CD")
        .forEach { assertNull(HuntLink.parseCode(it)) }
}
```

Progress tests: completing all 10 awards one badge; a second completion keeps the first date; a preview gives no badge and does not affect the Active hunt; `uncomplete` and `startOver` keep the badge; a new Sheet item leaves the badge; removing the last incomplete item awards it through `refreshBadge`; the same item id in two parks is independent; an empty hunt is never complete.
Store tests (temporary folder): state and photos survive a new instance; corrupt JSON gives empty progress, no exception; `savePhoto` returns false when the photo path is unwritable; `deleteAll` leaves no files.
Repository tests: network success saves the last good copy; network failure uses it; none saved uses the bundled copy; an HTML or malformed response counts as a failure.
- [ ] **Step 2: Run** `cd android && ./gradlew testDebugUnitTest --tests '*hunt*'`. Expected: compile failure.
- [ ] **Step 3: Implement.** Endpoint `api/hunt/v1/hunts.json`. Write files to a temporary name, then rename. Parse links with `java.net.URI`, not `android.net.Uri`, so unit tests run. Gson can leave non-null fields null, so validate before accepting data. Copy the Task 1 `hunts.json` to assets.
- [ ] **Step 4: Run** `./gradlew testDebugUnitTest`. Expected: PASS.
- [ ] **Step 5: Commit** `Add the Android scavenger hunt core`.

### Task 6: Android hunt screens, camera and dots

**Files:**
- Create: `ui/hunt/HuntViewModel.kt`, `ui/hunt/HuntListScreen.kt`, `ui/hunt/HuntScreen.kt`, `ui/hunt/HuntBadgeCard.kt`, `hunt/PendingHuntCode.kt`, `android/app/src/main/res/xml/hunt_camera_paths.xml`, `android/simulate_hunt.sh`
- Modify: `AndroidManifest.xml`, `MainActivity.kt`, `navigation/NavRoutes.kt`, `navigation/AppNavHost.kt`, `ui/trailtours/TrailToursScreen.kt`
- Test: `hunt/HuntViewModelTest.kt`, `hunt/PendingHuntCodeTest.kt`

**Interfaces:**
- Consumes: Task 5.
- Produces: `@Singleton class PendingHuntCode { val code: StateFlow<String?>; fun offer(link: String?); fun consume() }`; routes `HUNTS = "hunts"` and `HUNT = "hunt/{location}"` inside the Tours graph; `HuntViewModel.redeem(input: String)` with result `Found | AlreadyFound | Unknown | NeedsName`.

- [ ] **Step 1: Write failing tests:** a code offered before data loads is credited after load; with no name, `redeem` returns `NeedsName` and credits the item once the name is saved; unknown and repeat results; a blank or 41-character name is refused; a photo save failure does not complete the item. For dispatcher control use a constructor-injected `CoroutineDispatcher`; add no test library.
- [ ] **Step 2: Implement the view model and `PendingHuntCode`;** tests PASS.
- [ ] **Step 3: Build the screens.** Tours card first in the list: title `Scavenger Hunt`, text `Find 10 things at a park and earn a badge.` Hunt list: earned badges, Active parks with `n of total`, `Enter code`, change name, and confirmed `Delete all hunt data`. Checklist: icon plus the word `Found`, instructions, action, and confirmed `Start over`. NFC items say `Hold your phone against the dot. If a notification appears, tap it.`
- [ ] **Step 4: Add photos.** `TakePicture` through a `FileProvider` limited to `cacheDir/hunt_camera`, and `PickVisualMedia`. Keep the pending item id in `rememberSaveable` so it survives process death. Decode with `ImageDecoder`, longest side 1600 px, JPEG quality 80; this also drops photo location data. Delete the camera temp file.
- [ ] **Step 5: Add links.** On `MainActivity`: `launchMode="singleTop"`; a `VIEW` filter (`DEFAULT`, `BROWSABLE`, `autoVerify="true"`) and an `NDEF_DISCOVERED` filter (`DEFAULT`), both `https`, `trails.warringtoneac.org`, `pathPrefix="/hunt/t/"`; `android.permission.NFC` and `uses-feature android.hardware.nfc required="false"`. Offer the intent link in `onCreate` only when `savedInstanceState == null`, and in `onNewIntent`. Navigate only after the welcome screen. Leave `targetSdk` at 36: 37 changes NFC dispatch rules.
- [ ] **Step 6: Add `simulate_hunt.sh CODE`,** which starts package `org.warringtontownship.talkingtrails` with a `VIEW` intent for the dot link.
- [ ] **Step 7: Verify.** `./gradlew testDebugUnitTest lintDebug assembleDebug`. No emulator is set up on this Mac: create one (API 36), then check cold start and warm start by link, first launch by link, full completion to badge, relaunch, airplane mode, "Don't keep activities" during camera use, 200% font and TalkBack labels. Save screenshots to `outputs/hunt-android/`.
- [ ] **Step 8: Commit** `Add scavenger hunts to the Android app`.

### Task 7: iOS hunt core

**Files:**
- Create: `ios/WarringtonTalkingTrails/Model/HuntData.swift`, `Model/HuntProgress.swift`, `Service/HuntLink.swift`, `Service/HuntStore.swift`, `Service/HuntService.swift`, `Resources/hunts.json`, `ios/WarringtonTalkingTrailsTests/HuntTests.swift`
- Modify: `ios/WarringtonTalkingTrails.xcodeproj/project.pbxproj` (files are listed individually; add each to its target)

**Interfaces:**
- Produces: the same names, fields and rules as Task 5, in Swift: `struct Hunt`, `HuntItem`, `HuntData.find(code:) -> (Hunt, HuntItem)?`, `HuntLink.parseCode(_:) -> String?`, `HuntProgress` with `mutating complete(_:itemId:now:)`, `uncomplete(_:itemId:)`, `startOver(_:)`, `refreshBadge(_:now:)`; `@Observable final class HuntStore(root: URL)`; `@Observable final class HuntService(store:, fetch: () async throws -> Data)` with `load()`, `offer(link:)`, `redeem(_:) -> HuntRedeemResult` (`found, alreadyFound, unknown, needsName`), `setName(_:) -> Bool`, `pendingCode`.

- [ ] **Step 1: Write failing tests** mirroring every Task 5 test and the Task 6 Step 1 tests, with the same inputs and results. Add: the store root has `isExcludedFromBackup == true`.
- [ ] **Step 2: Run** `xcodebuild test -project ios/WarringtonTalkingTrails.xcodeproj -scheme WarringtonTalkingTrails -destination 'platform=iOS Simulator,name=Warrington v4 verification' -only-testing:WarringtonTalkingTrailsTests`. Expected: build failure.
- [ ] **Step 3: Implement.** Store under Application Support `/Hunt`, not `UserDefaults`, which is backed up. Write atomically.
- [ ] **Step 4: Run the tests.** Expected: PASS, including existing tests.
- [ ] **Step 5: Commit** `Add the iOS scavenger hunt core`.

### Task 8: iOS hunt screens, camera and dots

**Files:**
- Create: `ios/WarringtonTalkingTrails/HuntListView.swift`, `HuntView.swift`, `Supporting Views/HuntBadgeView.swift`, `Supporting Views/CameraPicker.swift`, `WarringtonTalkingTrails.entitlements`, `ios/simulate_hunt.sh`
- Modify: `TrailListView.swift`, `MainView.swift`, `WarringtonTalkingTrailsApp.swift`, `Info.plist`, `project.pbxproj`, `WarringtonTalkingTrailsUITests.swift`

- [ ] **Step 1: Write a failing UI test** `testHuntFromLink`: launch with argument `-hunt-test-data` (DEBUG only: an Active two-item hunt, one photo and one NFC with code `AB2CD`, in a temporary store), open Tours → Scavenger Hunt → park, enter `Sam`, enter code `ab2 cd`, and assert `1 of 2` and `Found`.
- [ ] **Step 2: Build the screens** with the Task 6 Step 3 copy and layout order, in the app's existing styles.
- [ ] **Step 3: Add photos.** `UIImagePickerController` for the camera, hidden when unavailable, and `PhotosPicker`. Same 1600 px and 0.8 quality. `NSCameraUsageDescription`: `The camera is used to take scavenger hunt photos, which stay on this device.` If camera access was denied, offer Settings and the photo picker.
- [ ] **Step 4: Add links.** Entitlement `com.apple.developer.associated-domains` = `applinks:trails.warringtoneac.org`; set `CODE_SIGN_ENTITLEMENTS` in both app configurations. Move `onOpenURL` out of `#if DEBUG`: hunt links go to `HuntService.offer`; `FakeBeacon` stays DEBUG only. Switch to Tours and open the hunt only after splash and welcome. In DEBUG, `warringtontalkingtrails://hunt?c=CODE` acts as a dot, used by `simulate_hunt.sh CODE`.
- [ ] **Step 5: Verify.** All unit and UI tests PASS. In the simulator check the same list as Task 6 Step 7 where it applies, plus largest Dynamic Type and VoiceOver labels. Build Release and confirm the DEBUG hunt handling is absent. Save screenshots to `outputs/hunt-ios/`.
- [ ] **Step 6: Commit** `Add scavenger hunts to the iOS app`.

### Task 9: Privacy page and guides

**Files:**
- Create: `docs/data/scavenger-hunt.md`
- Modify: `server/privacy.html`, `server/README.md`, `docs/data/publishing.md`, `docs/README.md`, `README.md`, `scripts/README.md`, `AGENTS.md`, `android/README.md`, `android/HOW_IT_WORKS.md`, `ios/HOW_IT_WORKS.md`, `ios/APP_STORE_RELEASE.md`

- [ ] **Step 1: Update the privacy page:** camera, chosen photos, NFC, name, progress and badges; all stay on the device, are left out of backups, and are removed by "Delete all hunt data" or uninstalling. Correct the "What the app does" text and update the date.
- [ ] **Step 2: Write the editor guide:** adding the three tabs from the starter CSVs, statuses, rewording an item, adding a dot, writing a dot (NTAG213 or larger, one URL record, test, then lock), printing its code, previewing a Draft hunt, going Active, and a table of all 14 codes with links.
- [ ] **Step 3: Update the rest:** the separate hunt contract and its immutability in `AGENTS.md`; run all Python tests; check links. **Commit** `Document scavenger hunts and update the privacy policy`.

### Task 10: Release preparation (each external step needs Steve)

- [ ] **Step 1: Get the Play app signing SHA-256** (Play Console → App integrity). Create `server/.well-known/assetlinks.json` with `delegate_permission/common.handle_all_urls`, package `org.warringtontownship.talkingtrails` and that fingerprint. Extend `test_hunt_links.py` to check the package and a 32-byte fingerprint. Commit.
- [ ] **Step 2: With approval, push and open the PR.** After merge, confirm both `.well-known` files, the landing page and `hunts.json` return 200, and Apple's copy at `https://app-site-association.cdn-apple.com/a/v1/trails.warringtoneac.org` matches.
- [ ] **Step 3: Steve adds the three tabs.** Confirm the publisher reports PASSED and unchanged.
- [ ] **Step 4: Prepare builds.** Refresh both bundled `hunts.json` files, bump versions, update `app-builds.json`, run `validate_app_builds.py` and all tests.
- [ ] **Step 5: Prove the iOS entitlement.** Export without uploading. This may enable Associated Domains on the Apple account, so ask first. Run `codesign -d --entitlements - Payload/*.app` on the IPA. The normal archive is unsigned, so the entitlement may be missing; if so, ad-hoc sign the archived app with the entitlements file (`codesign --force -s - --entitlements …`), export again, recheck, and document it in `APP_STORE_RELEASE.md`.
- [ ] **Step 6: With approval, upload test builds.** Test a real dot on an iPhone, an Android 16+ phone and an older Android phone: app closed, app open, app not installed. Review the store privacy answers. Give reviewers a preview code.
- [ ] **Step 7:** Release, install dots, and set each hunt Active once its dots work.
