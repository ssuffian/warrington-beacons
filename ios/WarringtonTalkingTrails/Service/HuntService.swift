//
//  HuntService.swift
//  WarringtonTalkingTrails
//

import Foundation
import Observation

/// What happened when a visitor tapped a dot or entered its code.
enum HuntRedeemResult: Equatable {
    case found(Hunt, HuntItem)
    case alreadyFound(Hunt, HuntItem)
    /// Kept until `setName` succeeds, then credited.
    case needsName(Hunt, HuntItem)
    case unknown
    case notSaved

    var hunt: Hunt? {
        switch self {
        case .found(let hunt, _), .alreadyFound(let hunt, _), .needsName(let hunt, _): return hunt
        case .unknown, .notSaved: return nil
        }
    }

    var message: String? {
        switch self {
        case .found(_, let item): return "Found: \(item.title)"
        case .alreadyFound: return "Already found"
        case .needsName: return nil
        case .unknown: return "This dot isn't part of a current hunt."
        case .notSaved: return "We couldn't save that. Please try again."
        }
    }
}

/// The hunts and one visitor's progress through them, shared by every hunt screen and dot link.
@MainActor
@Observable
final class HuntService {
    static let maxName = 40

    let store: HuntStore
    private(set) var data: HuntData?
    /// A tapped dot's link, held while the splash or welcome screen shows or hunts load.
    private(set) var pendingLink: URL?
    /// A short result for whichever hunt screen is showing.
    var message: String?

    @ObservationIgnored private let savedCopy: URL
    @ObservationIgnored private let bundledCopy: () throws -> Data
    @ObservationIgnored private let fetch: () async throws -> Data
    @ObservationIgnored private var loading: Task<HuntData, Never>?
    @ObservationIgnored private var awaitingName: (Hunt, HuntItem)?

    init(store: HuntStore, savedCopy: URL, bundledCopy: @escaping () throws -> Data,
         fetch: @escaping () async throws -> Data) {
        self.store = store
        self.savedCopy = savedCopy
        self.bundledCopy = bundledCopy
        self.fetch = fetch
    }

    var activeHunts: [Hunt] { data?.hunts.filter { !$0.isPreview } ?? [] }

    func hunt(id: String) -> Hunt? { data?.hunts.first { $0.id == id } }

    /// Loads once: from the network, else the last good copy, else the copy shipped in the app.
    @discardableResult
    func load() async -> HuntData {
        if let data { return data }
        return await reload()
    }

    private func reload() async -> HuntData {
        if let loading { return await loading.value }
        let task = Task { await self.fromNetwork() ?? self.fromSavedCopy() ?? self.fromBundle() }
        loading = task
        let loaded = await task.value
        loading = nil
        data = loaded
        return loaded
    }

    private func decode(_ data: Data) -> HuntData? { try? JSONDecoder().decode(HuntData.self, from: data) }

    private func fromNetwork() async -> HuntData? {
        guard let body = try? await fetch(), let hunts = decode(body) else { return nil }
        try? FileManager.default.createDirectory(at: savedCopy.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? body.write(to: savedCopy, options: .atomic)
        return hunts
    }

    private func fromSavedCopy() -> HuntData? { (try? Data(contentsOf: savedCopy)).flatMap(decode) }

    private func fromBundle() -> HuntData { (try? bundledCopy()).flatMap(decode) ?? HuntData(hunts: []) }

    /// Returns whether the link belongs to a hunt dot.
    @discardableResult
    func offer(link: URL) -> Bool {
        guard HuntLink.isDot(link) else { return false }
        pendingLink = link
        return true
    }

    /// Nil when no dot is waiting.
    func redeemPending() async -> HuntRedeemResult? {
        guard let link = pendingLink else { return nil }
        pendingLink = nil
        return await redeem(link.absoluteString)
    }

    func redeem(_ input: String) async -> HuntRedeemResult {
        guard let code = HuntLink.parseCode(input) else { return .unknown }
        var match = await load().find(code: code)
        // The app may have been open since before this dot was added, so look once more.
        if match == nil { match = await reload().find(code: code) }
        guard let (hunt, item) = match else { return .unknown }
        if store.progress.name.isEmpty {
            awaitingName = (hunt, item)
            return .needsName(hunt, item)
        }
        if store.progress.isFound(hunt, itemId: item.id) { return .alreadyFound(hunt, item) }
        return complete(hunt, item.id) ? .found(hunt, item) : .notSaved
    }

    /// False if the name is not 1 to 40 characters, or cannot be saved.
    func setName(_ input: String) -> Bool {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= Self.maxName else { return false }
        let waiting = awaitingName
        let saved = store.update { progress in
            progress.name = name
            if let (hunt, item) = waiting { found(hunt, item.id, in: &progress) }
        }
        if saved { awaitingName = nil }
        return saved
    }

    func cancelName() { awaitingName = nil }

    func savePhoto(_ hunt: Hunt, itemId: String, jpeg: Data) -> Bool {
        store.savePhoto(hunt, itemId: itemId, jpeg: jpeg) && complete(hunt, itemId)
    }

    func removePhoto(_ hunt: Hunt, itemId: String) -> Bool {
        guard store.update({ $0.uncomplete(hunt, itemId: itemId) }) else { return false }
        store.deletePhoto(hunt, itemId: itemId)
        return true
    }

    func startOver(_ hunt: Hunt) -> Bool {
        guard store.update({ $0.startOver(hunt) }) else { return false }
        store.deletePhotos(hunt)
        return true
    }

    /// Awards the badge if a Sheet edit removed the only items left to find.
    func opened(_ huntId: String) {
        guard let hunt = hunt(id: huntId) else { return }
        store.update { $0.refreshBadge(hunt, now: Date()) }
    }

    private func complete(_ hunt: Hunt, _ itemId: String) -> Bool {
        store.update { found(hunt, itemId, in: &$0) }
    }

    /// One item can finish several badges at its park.
    private func found(_ hunt: Hunt, _ itemId: String, in progress: inout HuntProgress) {
        let now = Date()
        progress.complete(hunt, itemId: itemId, now: now)
        for other in data?.hunts ?? [] where other.progressKey == hunt.progressKey {
            progress.refreshBadge(other, now: now)
        }
    }
}

extension HuntService {
    static let shared: HuntService = {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-hunt-test-data") { return uiTest }
        #endif
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return HuntService(
            store: HuntStore(root: support.appendingPathComponent("Hunt")),
            savedCopy: support.appendingPathComponent("hunts.json"),
            bundledCopy: {
                guard let url = Bundle.main.url(forResource: "hunts", withExtension: "json") else {
                    throw CocoaError(.fileNoSuchFile)
                }
                return try Data(contentsOf: url)
            },
            fetch: {
                let base = BASE_URL_STRING.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                // Signal is weak on the trails; a tapped dot should not wait long for it.
                let request = URLRequest(url: getUrl("\(base)/api/hunt/v1/hunts.json"),
                                         cachePolicy: .reloadRevalidatingCacheData, timeoutInterval: 10)
                let (data, response) = try await URLSession.shared.data(for: request)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
                return data
            })
    }()
}

#if DEBUG
extension HuntService {
    /// For testScavengerHunt: one short active hunt and an empty temporary folder.
    private static var uiTest: HuntService {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let hunt = Hunt(id: "test", badge: "Test Spotter", location: "test", name: "Test Park", status: "Active", items: [
            HuntItem(id: "web", title: "Test web", instructions: "Find a web.", type: "photo", codes: [], lookFor: "spiderweb"),
            HuntItem(id: "dot", title: "Test dot", instructions: "Find the dot.", type: "nfc", codes: ["AB2CD"])
        ])
        return HuntService(store: HuntStore(root: folder), savedCopy: folder.appendingPathComponent("hunts.json"),
                           bundledCopy: { try JSONEncoder().encode(HuntData(hunts: [hunt])) },
                           fetch: { throw URLError(.notConnectedToInternet) })
    }
}
#endif
