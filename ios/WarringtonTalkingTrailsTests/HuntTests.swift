//
//  HuntTests.swift
//  WarringtonTalkingTrailsTests
//
//  The same cases as the Android tests in org.warringtontownship.parks.android.hunt:
//  both apps must follow identical hunt rules.
//

import CoreLocation
import XCTest
@testable import WarringtonTalkingTrails

private func hunt(_ location: String = "park", status: String = "Active", count: Int = 10, code: String = "AB2CD", id: String? = nil) -> Hunt {
    Hunt(id: id ?? location, badge: "Badge \(id ?? location)", location: location, name: "Park \(location)", status: status, items: (0..<count).map { index in
        let last = index == count - 1
        return HuntItem(id: "i\(index + 1)", title: "Item \(index + 1)", instructions: "Find it",
                        type: last ? "nfc" : "photo", codes: last ? [code] : [])
    })
}

private let day1 = Date(timeIntervalSince1970: 1_800_000_000)
private let day2 = Date(timeIntervalSince1970: 1_800_100_000)

private func temporaryFolder() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
}

final class HuntLinkTests: XCTestCase {
    func testAcceptsTypedCodesAndDotLinks() {
        for input in ["ab2cd", " AB2 CD ", "AB2-CD", "https://trails.warringtoneac.org/hunt/t/?c=ab2cd",
                      " https://trails.warringtoneac.org/hunt/t/?c=AB2CD\n"] {
            XCTAssertEqual(HuntLink.parseCode(input), "AB2CD", input)
        }
    }

    func testRejectsAnythingElse() {
        for input in ["", "AB2C", "AB2CDE", "AB0CD", "ÀB2CD", "https://example.com/hunt/t/?c=AB2CD",
                      "https://trails.warringtoneac.org/x?c=AB2CD", "https://trails.warringtoneac.org/hunt/t/",
                      "https://trails.warringtoneac.org/hunt/t/?d=AB2CD", "http://[bad"] {
            XCTAssertNil(HuntLink.parseCode(input), input)
        }
    }

    func testFindsTheHuntAndItemForACode() {
        let data = HuntData(hunts: [hunt("a", code: "AAAAA"), hunt("b", code: "BBBBB")])
        XCTAssertEqual(data.find(code: "BBBBB")?.0.location, "b")
        XCTAssertEqual(data.find(code: "BBBBB")?.1.id, "i10")
        XCTAssertNil(data.find(code: "CCCCC"))
    }
}

final class HuntProgressTests: XCTestCase {
    private func completed(_ hunt: Hunt, _ progress: HuntProgress = HuntProgress(), at date: Date = day1) -> HuntProgress {
        var progress = progress
        for item in hunt.items { progress.complete(hunt, itemId: item.id, now: date) }
        return progress
    }

    func testCompletingEveryItemAwardsOneBadge() {
        var progress = HuntProgress()
        for item in hunt().items.dropLast() { progress.complete(hunt(), itemId: item.id, now: day1) }
        XCTAssertTrue(progress.badges.isEmpty)
        progress.complete(hunt(), itemId: "i10", now: day2)
        XCTAssertEqual(progress.badges.map { [$0.id, $0.name, $0.parkName] }, [["park", "Badge park", "Park park"]])
        XCTAssertEqual(progress.badges[0].earnedAt, day2)
        // Copied into the badge, so it still shows what was found after the hunt changes.
        XCTAssertEqual(progress.badges[0].items.count, 10)
        XCTAssertEqual(progress.badges[0].items.first, HuntBadgeItem(id: "i1", title: "Item 1", isPhoto: true, foundAt: day1))
        XCTAssertEqual(progress.badges[0].items.last, HuntBadgeItem(id: "i10", title: "Item 10", isPhoto: false, foundAt: day2))
    }

    func testCompletingAgainKeepsTheFirstDate() {
        var progress = HuntProgress()
        progress.complete(hunt(), itemId: "i1", now: day1)
        progress.complete(hunt(), itemId: "i1", now: day2)
        XCTAssertEqual(progress.completed["park"]?["i1"], day1)
    }

    func testASecondFullRunKeepsTheFirstBadge() {
        var progress = completed(hunt())
        progress.startOver(hunt())
        XCTAssertEqual(completed(hunt(), progress, at: day2).badges.map(\.earnedAt), [day1])
    }

    func testAPreviewEarnsNoBadgeAndIsKeptApart() {
        let progress = completed(hunt(status: "Draft"))
        XCTAssertTrue(progress.badges.isEmpty)
        XCTAssertEqual(progress.foundCount(hunt()), 0)
        XCTAssertEqual(progress.foundCount(hunt(status: "Draft")), 10)
    }

    func testRemovingItemsOrStartingOverKeepsTheBadge() {
        var progress = completed(hunt())
        progress.uncomplete(hunt(), itemId: "i1")
        XCTAssertFalse(progress.isFound(hunt(), itemId: "i1"))
        XCTAssertEqual(progress.badges.count, 1)
        progress.startOver(hunt())
        XCTAssertEqual(progress.foundCount(hunt()), 0)
        XCTAssertEqual(progress.badges.count, 1)
    }

    func testSheetChangesNeverRemoveABadgeAndCanCompleteAHunt() {
        var done = completed(hunt())
        done.refreshBadge(hunt(count: 11), now: day2)
        XCTAssertEqual(done.badges.count, 1)
        var nine = HuntProgress()
        for index in 1...9 { nine.complete(hunt(), itemId: "i\(index)", now: day1) }
        nine.refreshBadge(hunt(count: 9), now: day2)
        XCTAssertEqual(nine.badges.count, 1)
    }

    func testItemsNoLongerInTheHuntAreNotCounted() {
        XCTAssertEqual(completed(hunt()).foundCount(hunt(count: 5)), 5)
    }

    func testParksAreIndependent() {
        var progress = HuntProgress()
        progress.complete(hunt("a"), itemId: "i1", now: day1)
        XCTAssertTrue(progress.isFound(hunt("a"), itemId: "i1"))
        XCTAssertFalse(progress.isFound(hunt("b"), itemId: "i1"))
    }

    func testAnItemSharedByTwoBadgesAtAParkCountsForBoth() {
        let big = hunt()
        var small = hunt(id: "small")
        small.items = Array(big.items.prefix(2))
        var progress = HuntProgress()
        progress.complete(big, itemId: "i1", now: day1)
        progress.complete(big, itemId: "i2", now: day1)
        progress.refreshBadge(small, now: day1)
        XCTAssertEqual(progress.badges.map(\.id), ["small"])
        small.items.removeLast()
        progress.startOver(small)
        XCTAssertFalse(progress.isFound(big, itemId: "i1"))
        XCTAssertTrue(progress.isFound(big, itemId: "i2"))
    }

    func testAnEmptyHuntIsNeverComplete() {
        var progress = HuntProgress()
        progress.refreshBadge(hunt(count: 0), now: day1)
        XCTAssertTrue(progress.badges.isEmpty)
    }
}

final class HuntStoreTests: XCTestCase {
    private var root = temporaryFolder()

    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    func testProgressAndPhotosSurviveARestartWithoutBackup() throws {
        let store = HuntStore(root: root)
        XCTAssertTrue(store.update { $0.complete(hunt(), itemId: "i1", now: day1) })
        XCTAssertTrue(store.savePhoto(hunt(), itemId: "i1", jpeg: Data([1, 2])))
        let reopened = HuntStore(root: root)
        XCTAssertEqual(reopened.progress, store.progress)
        XCTAssertEqual(try reopened.photoURL(hunt(), itemId: "i1").map { try Data(contentsOf: $0) }, Data([1, 2]))
        XCTAssertEqual(try root.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
    }

    func testDamagedProgressOpensAsEmpty() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        for text in ["{not json", "", "[]", "null", #"{"name":null}"#] {
            try Data(text.utf8).write(to: root.appendingPathComponent("progress.json"))
            XCTAssertEqual(HuntStore(root: root).progress, HuntProgress(), text)
        }
    }

    func testReportsWhatCannotBeSaved() throws {
        try Data("a file where the folder should be".utf8).write(to: root)
        let store = HuntStore(root: root)
        XCTAssertFalse(store.savePhoto(hunt(), itemId: "i1", jpeg: Data([1])))
        XCTAssertNil(store.photoURL(hunt(), itemId: "i1"))
        XCTAssertFalse(store.update { $0.complete(hunt(), itemId: "i1", now: day1) })
        XCTAssertEqual(store.progress, HuntProgress())
    }

    func testPreviewAndActivePhotosAreSeparate() {
        let store = HuntStore(root: root)
        XCTAssertTrue(store.savePhoto(hunt(status: "Draft"), itemId: "i1", jpeg: Data([1])))
        XCTAssertNil(store.photoURL(hunt(), itemId: "i1"))
    }

    func testABadgeKeepsItsPhotosAfterStartingOver() throws {
        let small = hunt(count: 2)
        let store = HuntStore(root: root)
        XCTAssertTrue(store.savePhoto(small, itemId: "i1", jpeg: Data([7])))
        XCTAssertTrue(store.update { $0.complete(small, itemId: "i1", now: day1); $0.complete(small, itemId: "i2", now: day1) })
        store.update { $0.startOver(small) }
        store.deletePhotos(small)
        XCTAssertTrue(store.savePhoto(small, itemId: "i1", jpeg: Data([9])))
        let reopened = HuntStore(root: root)
        let badge = try XCTUnwrap(reopened.progress.badges.first)
        XCTAssertEqual(try reopened.badgePhotoURL(badge, itemId: "i1").map { try Data(contentsOf: $0) }, Data([7]))
        XCTAssertNil(reopened.badgePhotoURL(badge, itemId: "i2"))
        reopened.deleteAll()
        XCTAssertNil(reopened.badgePhotoURL(badge, itemId: "i1"))
    }

    func testABadgeWhosePhotosCannotBeCopiedIsNotAwardedYet() throws {
        let small = hunt(count: 2)
        let store = HuntStore(root: root)
        XCTAssertTrue(store.savePhoto(small, itemId: "i1", jpeg: Data([7])))
        store.update { $0.complete(small, itemId: "i1", now: day1) }
        try Data("in the way".utf8).write(to: root.appendingPathComponent("photos/badge.park"))
        XCTAssertFalse(store.update { $0.complete(small, itemId: "i2", now: day1) })
        XCTAssertTrue(store.progress.badges.isEmpty)
    }

    func testDeletesOnePhotoOneHuntOrEverything() throws {
        let store = HuntStore(root: root)
        for (park, item) in [("a", "i1"), ("a", "i2"), ("b", "i1")] {
            XCTAssertTrue(store.savePhoto(hunt(park), itemId: item, jpeg: Data([1])))
        }
        store.deletePhoto(hunt("a"), itemId: "i1")
        XCTAssertNil(store.photoURL(hunt("a"), itemId: "i1"))
        store.deletePhotos(hunt("a"))
        XCTAssertNil(store.photoURL(hunt("a"), itemId: "i2"))
        XCTAssertNotNil(store.photoURL(hunt("b"), itemId: "i1"))
        store.update { $0.complete(hunt("a"), itemId: "i1", now: day1) }
        store.deleteAll()
        XCTAssertEqual(store.progress, HuntProgress())
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
        XCTAssertTrue(store.update { $0.complete(hunt("a"), itemId: "i1", now: day1) })
        XCTAssertEqual(try root.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
    }
}

@MainActor
final class HuntServiceTests: XCTestCase {
    private struct Offline: Error {}
    private var root = temporaryFolder()
    private var served = Data()
    private var fails = false
    private var fetches = 0
    private let link = URL(string: "https://trails.warringtoneac.org/hunt/t/?c=AB2CD")!

    override func setUp() async throws {
        root = temporaryFolder()
        serve([hunt(), hunt("draft", status: "Draft", code: "DRAFT")])
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: root) }

    private func serve(_ hunts: [Hunt]) { served = try! JSONEncoder().encode(HuntData(hunts: hunts)) }

    private func service() -> HuntService {
        HuntService(store: HuntStore(root: root.appendingPathComponent("store")),
                    savedCopy: root.appendingPathComponent("hunts.json"),
                    bundledCopy: { try JSONEncoder().encode(HuntData(hunts: [hunt("bundled")])) },
                    fetch: { [unowned self] in
                        fetches += 1
                        if fails { throw Offline() }
                        return served
                    })
    }

    func testUsesNetworkThenSavedThenBundledCopy() async {
        fails = true
        var data = await service().load()
        XCTAssertEqual(data.hunts.first?.location, "bundled")
        fails = false
        data = await service().load()
        XCTAssertEqual(data.hunts.first?.location, "park")
        fails = true
        data = await service().load()
        XCTAssertEqual(data.hunts.first?.location, "park")
    }

    func testAnUnusableResponseCountsAsAFailure() async {
        _ = await service().load()
        for body in ["<html>Sign in to Wi-Fi</html>", "{}", "null", #"{"hunts":[{"location":"x"}]}"#, #"{"hunts":[null]}"#] {
            served = Data(body.utf8)
            let data = await service().load()
            XCTAssertEqual(data.hunts.first?.location, "park", body)
        }
    }

    func testTheBundledFileDecodes() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "hunts", withExtension: "json"))
        let data = try JSONDecoder().decode(HuntData.self, from: Data(contentsOf: url))
        XCTAssertEqual(data.hunts.map(\.items.count), [10, 10, 10, 10])
    }

    func testADotTappedBeforeDataLoadsIsCredited() async {
        let service = service()
        XCTAssertTrue(service.offer(link: link))
        XCTAssertEqual(service.pendingLink, link)
        var result = await service.redeemPending()
        XCTAssertEqual(result, .found(hunt(), hunt().items[9]))
        XCTAssertNil(service.pendingLink)
        XCTAssertTrue(service.store.progress.isFound(hunt(), itemId: "i10"))
        result = await service.redeemPending()
        XCTAssertNil(result)
    }

    func testOnlyHuntLinksAreTaken() {
        XCTAssertFalse(service().offer(link: URL(string: "warringtontalkingtrails://fakebeacon?minor=1")!))
    }

    func testTheHuntTabShowsForALiveHuntOrAnythingSaved() async {
        serve([hunt(status: "Draft")])
        let service = service()
        XCTAssertFalse(service.showsTab)
        await service.load()
        XCTAssertFalse(service.showsTab)
        _ = await service.redeem("AB2CD")
        XCTAssertTrue(service.showsTab)
        service.store.deleteAll()
        XCTAssertFalse(service.showsTab)
        serve([hunt()])
        await service.refresh()
        XCTAssertTrue(service.showsTab)
    }

    func testReportsRepeatsAndUnknownCodes() async {
        let service = service()
        _ = await service.redeem("AB2CD")
        var result = await service.redeem("AB2CD")
        XCTAssertEqual(result, .alreadyFound(hunt(), hunt().items[9]))
        result = await service.redeem("ZZZZZ")
        XCTAssertEqual(result, .unknown)
        result = await service.redeem("hello")
        XCTAssertEqual(result, .unknown)
    }

    func testAnUnknownCodeChecksForNewerHunts() async {
        let service = service()
        _ = await service.load()
        _ = await service.load()
        XCTAssertEqual(fetches, 1)
        serve([hunt(code: "NEWXX")])
        let result = await service.redeem("NEWXX")
        XCTAssertEqual(result, .found(hunt(code: "NEWXX"), hunt(code: "NEWXX").items[9]))
        XCTAssertEqual(fetches, 2)
    }

    func testAFindIsNeverRecordedAsAPreviewFromAnOldCopy() async {
        // The copy in the app, or one saved before launch day, still says Draft.
        serve([hunt(status: "Draft")])
        _ = await service().load()
        fails = true
        let service = service()
        var result = await service.redeem("AB2CD")
        XCTAssertEqual(result, .offline)
        XCTAssertEqual(service.store.progress.foundCount(hunt(status: "Draft")), 0)
        serve([hunt()])
        fails = false
        result = await service.redeem("AB2CD")
        XCTAssertEqual(result, .found(hunt(), hunt().items[9]))
    }

    func testADraftIsCheckedAgainInCaseItWentLive() async {
        serve([hunt(status: "Draft")])
        let service = service()
        _ = await service.load()
        serve([hunt()])
        let result = await service.redeem("AB2CD")
        XCTAssertEqual(result, .found(hunt(), hunt().items[9]))
    }

    func testOfflineKnownDotsCountAndUnknownOnesAskForAConnection() async {
        _ = await service().load()
        fails = true
        let service = service()
        var result = await service.redeem("AB2CD")
        XCTAssertEqual(result, .found(hunt(), hunt().items[9]))
        result = await service.redeem("ZZZZZ")
        XCTAssertEqual(result, .offline)
        result = await service.redeem("hello")
        XCTAssertEqual(result, .unknown)
    }

    func testRefreshingNeverReplacesDownloadedHuntsWithAnOlderCopy() async {
        let service = service()
        _ = await service.load()
        try? FileManager.default.removeItem(at: root.appendingPathComponent("hunts.json"))
        fails = true
        await service.refresh()
        XCTAssertEqual(service.data?.hunts.first?.location, "park")
        fails = false
        serve([hunt("new")])
        await service.refresh()
        XCTAssertEqual(service.data?.hunts.first?.location, "new")
    }

    func testDraftsAreNeverListedButOpenByCode() async {
        let service = service()
        _ = await service.load()
        XCTAssertEqual(service.activeHunts.map(\.location), ["park"])
        let result = await service.redeem("DRAFT")
        XCTAssertEqual(result.hunt?.isPreview, true)
    }

    func testOneDotCountsForEveryBadgeAtTheParkThatUsesIt() async {
        var dotOnly = hunt(id: "dots")
        dotOnly.items = [hunt().items[9]]
        serve([hunt(), dotOnly])
        let service = service()
        _ = await service.redeem("AB2CD")
        XCTAssertEqual(service.store.progress.badges.map(\.id), ["dots"])
    }

    func testACodeTypedInAnotherParksHuntAsksBeforeCounting() async {
        let here = hunt("a", code: "AAAAA"), there = hunt("b", code: "BBBBB")
        serve([here, there])
        let service = service()
        var result = await service.redeem("bbb-bb", inHunt: "a")
        XCTAssertEqual(result, .otherHunt(code: "BBBBB", there, there.items[9], current: here))
        XCTAssertEqual(service.store.progress.foundCount(there), 0)
        result = await service.redeem("BBBBB")
        XCTAssertEqual(result, .found(there, there.items[9]))
        result = await service.redeem("AAAAA", inHunt: "a")
        XCTAssertEqual(result, .found(here, here.items[9]))
    }

    func testACodeTypedForADraftHuntIsNotOffered() async {
        let draft = hunt("b", status: "Draft", code: "BBBBB")
        serve([draft, hunt("a", status: "Draft", code: "CCCCC", id: "next"), hunt("a", code: "AAAAA")])
        let service = service()
        var result = await service.redeem("BBBBB", inHunt: "a")
        XCTAssertEqual(result, .unknown)
        result = await service.redeem("CCCCC", inHunt: "a")
        XCTAssertEqual(result, .unknown)
        XCTAssertTrue(service.store.progress.isEmpty)
        // Staff can still type the codes of a draft they opened from its dot.
        result = await service.redeem("BBBBB", inHunt: "b")
        XCTAssertEqual(result, .found(draft, draft.items[9]))
    }

    func testACodeTypedInEitherBadgeAtItsParkCountsWithoutAsking() async {
        var dotOnly = hunt(id: "dots")
        dotOnly.items = [hunt().items[9]]
        serve([hunt(), dotOnly])
        var result = await service().redeem("AB2CD", inHunt: "dots")
        XCTAssertEqual(result, .found(dotOnly, dotOnly.items[0]))
        try? FileManager.default.removeItem(at: root)
        let photos = hunt(code: "PPPPP", id: "photos")
        serve([hunt(), photos])
        result = await service().redeem("PPPPP", inHunt: "park")
        XCTAssertEqual(result, .found(photos, photos.items[9]))
    }

    func testAnActiveHuntIsPreferredOverADraftThatSharesItsDot() async {
        serve([hunt(status: "Draft", id: "next"), hunt()])
        let service = service()
        let result = await service.redeem("AB2CD")
        XCTAssertEqual(result.hunt?.id, "park")
    }

    func testPhotosCompleteAndReopenItems() {
        let service = service()
        XCTAssertTrue(service.savePhoto(hunt(), itemId: "i1", jpeg: Data([1])))
        XCTAssertTrue(service.store.progress.isFound(hunt(), itemId: "i1"))
        XCTAssertTrue(service.removePhoto(hunt(), itemId: "i1"))
        XCTAssertFalse(service.store.progress.isFound(hunt(), itemId: "i1"))
        XCTAssertNil(service.store.photoURL(hunt(), itemId: "i1"))
    }

    func testAPhotoThatCannotBeSavedDoesNotCompleteTheItem() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data("not a folder".utf8).write(to: root.appendingPathComponent("store"))
        let service = service()
        XCTAssertFalse(service.savePhoto(hunt(), itemId: "i1", jpeg: Data([1])))
        XCTAssertFalse(service.store.progress.isFound(hunt(), itemId: "i1"))
    }

    func testOpeningAHuntFinishedByASheetEditAwardsItsBadge() async {
        let first = service()
        for index in 1...9 { XCTAssertTrue(first.savePhoto(hunt(), itemId: "i\(index)", jpeg: Data([1]))) }
        var shorter = hunt()
        shorter.items.removeLast()
        serve([shorter])
        let later = service()
        _ = await later.load()
        later.opened("park")
        XCTAssertEqual(later.store.progress.badges.count, 1)
    }
}

final class PhotoCheckTests: XCTestCase {
    func testAcceptsAPhotoWithAnyExpectedLabel() {
        XCTAssertFalse(PhotoCheck.isUnsure("spiderweb", found: ["outdoor", "spiderweb"]))
        XCTAssertFalse(PhotoCheck.isUnsure("flower", found: ["blossom"]))
        XCTAssertFalse(PhotoCheck.isUnsure("leaves", found: ["foliage"]))
        XCTAssertFalse(PhotoCheck.isUnsure("nature", found: ["rocks"]))
    }

    func testAsksAboutAPhotoWithoutOne() {
        XCTAssertTrue(PhotoCheck.isUnsure("spiderweb", found: ["interior_room"]))
        XCTAssertTrue(PhotoCheck.isUnsure("flower", found: []))
    }

    func testRecognitionRunsOnAPhoto() async throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "field-photo", withExtension: "jpg"))
        let found = await PhotoCheck.labels(in: try Data(contentsOf: url))
        let labels = try XCTUnwrap(found, "Recognition should run")
        // Which labels it finds is only meaningful on a real iPhone: the simulator's differ.
        XCTAssertFalse(labels.isEmpty)
        XCTAssertTrue(PhotoCheck.isUnsure("spiderweb", found: labels))
    }

    func testAsksOneQuestionWhateverTheReasons() {
        XCTAssertNil(PhotoCheck.question(itemTitle: "Web", unlikely: false, awayFrom: nil))
        XCTAssertEqual(PhotoCheck.question(itemTitle: "Web", unlikely: true, awayFrom: nil),
                       "We're not sure it shows this item: Web. You can use it anyway.")
        XCTAssertEqual(PhotoCheck.question(itemTitle: "Web", unlikely: false, awayFrom: "Mill Creek Park"),
                       "You don't seem to be at Mill Creek Park. You can use it anyway.")
        XCTAssertEqual(PhotoCheck.question(itemTitle: "Web", unlikely: true, awayFrom: "Mill Creek Park"),
                       "You don't seem to be at Mill Creek Park, and we're not sure it shows this item: Web. You can use it anyway.")
    }

    func testNeverAsksWhenItCannotTell() {
        XCTAssertFalse(PhotoCheck.isUnsure(nil, found: ["interior_room"]))
        XCTAssertFalse(PhotoCheck.isUnsure("flower", found: nil))
        XCTAssertFalse(PhotoCheck.isUnsure("something-newer", found: ["interior_room"]))
    }
}

final class ParkCheckTests: XCTestCase {
    // Two points about 1.1 km apart, north to south. 0.001 degrees of latitude is 111 m.
    private let park = [CLLocation(latitude: 40.250, longitude: -75.17), CLLocation(latitude: 40.240, longitude: -75.17)]

    private func isAway(_ latitude: Double, _ longitude: Double, accuracy: Double = 5) -> Bool {
        ParkCheck.isAway(park: park, from: CLLocation(coordinate: .init(latitude: latitude, longitude: longitude), altitude: 0,
                                                     horizontalAccuracy: accuracy, verticalAccuracy: -1, timestamp: Date()))
    }

    func testAsksOnlyWhenClearlyAwayFromEveryPartOfThePark() {
        XCTAssertFalse(isAway(40.250, -75.17))
        XCTAssertFalse(isAway(40.2533, -75.17))
        XCTAssertTrue(isAway(40.2545, -75.17))
        XCTAssertFalse(isAway(40.2368, -75.17))
        XCTAssertFalse(isAway(40.250, -75.1655))
        XCTAssertTrue(isAway(40.250, -75.165))
    }

    func testGivesAnUncertainLocationTheBenefitOfTheDoubt() {
        XCTAssertFalse(isAway(40.2545, -75.17, accuracy: 200))
        XCTAssertFalse(isAway(40.2545, -75.17, accuracy: -1))
        XCTAssertFalse(ParkCheck.isAway(park: [], from: CLLocation(latitude: 0, longitude: 0)))
    }
}
