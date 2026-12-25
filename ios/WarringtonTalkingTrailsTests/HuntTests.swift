//
//  HuntTests.swift
//  WarringtonTalkingTrailsTests
//
//  The same cases as the Android tests in org.warringtontownship.parks.android.hunt:
//  both apps must follow identical hunt rules.
//

import XCTest
@testable import WarringtonTalkingTrails

private func hunt(_ location: String = "park", status: String = "Active", count: Int = 10, code: String = "AB2CD") -> Hunt {
    Hunt(location: location, name: "Park \(location)", status: status, items: (0..<count).map { index in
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
        XCTAssertEqual(progress.badges, [HuntBadge(location: "park", parkName: "Park park", earnedAt: day2)])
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
        XCTAssertTrue(store.update { $0.name = "Sam"; $0.complete(hunt(), itemId: "i1", now: day1) })
        XCTAssertTrue(store.savePhoto(hunt(), itemId: "i1", jpeg: Data([1, 2])))
        let reopened = HuntStore(root: root)
        XCTAssertEqual(reopened.progress, store.progress)
        XCTAssertEqual(reopened.progress.name, "Sam")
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
        XCTAssertFalse(store.update { $0.name = "Sam" })
        XCTAssertEqual(store.progress, HuntProgress())
    }

    func testPreviewAndActivePhotosAreSeparate() {
        let store = HuntStore(root: root)
        XCTAssertTrue(store.savePhoto(hunt(status: "Draft"), itemId: "i1", jpeg: Data([1])))
        XCTAssertNil(store.photoURL(hunt(), itemId: "i1"))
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
        store.update { $0.name = "Sam" }
        store.deleteAll()
        XCTAssertEqual(store.progress, HuntProgress())
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.path))
        XCTAssertTrue(store.update { $0.name = "Again" })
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
        XCTAssertTrue(service.setName("Sam"))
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

    func testWithoutANameTheTapWaitsForOne() async {
        let service = service()
        let result = await service.redeem("ab2cd")
        XCTAssertEqual(result, .needsName(hunt(), hunt().items[9]))
        XCTAssertEqual(service.store.progress.foundCount(hunt()), 0)
        XCTAssertTrue(service.setName(" Sam "))
        XCTAssertEqual(service.store.progress.name, "Sam")
        XCTAssertTrue(service.store.progress.isFound(hunt(), itemId: "i10"))
    }

    func testCancellingTheNameForgetsTheTap() async {
        let service = service()
        _ = await service.redeem("ab2cd")
        service.cancelName()
        XCTAssertTrue(service.setName("Sam"))
        XCTAssertEqual(service.store.progress.foundCount(hunt()), 0)
    }

    func testReportsRepeatsAndUnknownCodes() async {
        let service = service()
        XCTAssertTrue(service.setName("Sam"))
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
        XCTAssertTrue(service.setName("Sam"))
        _ = await service.load()
        _ = await service.load()
        XCTAssertEqual(fetches, 1)
        serve([hunt(code: "NEWXX")])
        let result = await service.redeem("NEWXX")
        XCTAssertEqual(result, .found(hunt(code: "NEWXX"), hunt(code: "NEWXX").items[9]))
        XCTAssertEqual(fetches, 2)
    }

    func testDraftsAreNeverListedButOpenByCode() async {
        let service = service()
        XCTAssertTrue(service.setName("Sam"))
        _ = await service.load()
        XCTAssertEqual(service.activeHunts.map(\.location), ["park"])
        let result = await service.redeem("DRAFT")
        XCTAssertEqual(result.hunt?.isPreview, true)
    }

    func testNamesMustBeOneToFortyCharacters() {
        let service = service()
        XCTAssertFalse(service.setName("   "))
        XCTAssertFalse(service.setName(String(repeating: "x", count: 41)))
        XCTAssertTrue(service.setName(String(repeating: "x", count: 40)))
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
