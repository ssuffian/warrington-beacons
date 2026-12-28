//
//  PhotoCheck.swift
//  WarringtonTalkingTrails
//

import CoreLocation
import CoreML
import Vision

/// Gently checks a photo on the phone. It can only ask "use it anyway?", never refuse one.
enum PhotoCheck {
    /// Vision label names for each `lookFor` value in the master Sheet.
    private static let labels: [String: Set<String>] = {
        let flowers: Set<String> = ["flower", "blossom", "bouquet", "flower_arrangement", "daffodil", "daisy", "dandelion",
                                    "lily", "orchid", "rose", "sunflower", "tulip", "cornflower", "clover"]
        let plants: Set<String> = ["foliage", "plant", "decorative_plant", "ivy", "maple_tree", "oak_tree", "tree", "ferns",
                                   "shrub", "herb", "branch", "clover"]
        return ["spiderweb": ["spiderweb", "spider"],
                "flower": flowers,
                "leaves": plants.union(flowers),
                "nature": plants.union(flowers).union(["rocks", "acorn", "nut", "chestnut", "seed", "seashell", "wood_natural",
                                                       "mushroom", "moss", "nest", "fruit"])]
    }()
    /// Low on purpose. In 41 sample park photos, real wildflowers often scored only 0.01 to 0.07,
    /// while photos of anything else stayed below 0.01.
    private static let minConfidence: Float = 0.01

    static func canCheck(_ lookFor: String?) -> Bool { lookFor.map { labels[$0] != nil } ?? false }

    /// `found` is nil when recognition was unavailable.
    static func isUnsure(_ lookFor: String?, found: [String]?) -> Bool {
        guard let lookFor, let expected = labels[lookFor], let found else { return false }
        return expected.isDisjoint(with: found)
    }

    static func labels(in jpeg: Data) async -> [String]? {
        await Task.detached(priority: .userInitiated) {
            let request = VNClassifyImageRequest()
            #if targetEnvironment(simulator)
            // The simulator has no graphics or neural hardware for this.
            if let cpu = try? request.supportedComputeStageDevices[.main]?.first(where: {
                if case .cpu = $0 { return true } else { return false }
            }) { request.setComputeDevice(cpu, for: .main) }
            #endif
            guard (try? VNImageRequestHandler(data: jpeg).perform([request])) != nil else { return nil }
            return request.results?.filter { $0.confidence >= minConfidence }.map(\.identifier)
        }.value
    }
}

extension PhotoCheck {
    /// What to ask before using a photo, or nil to use it without asking. `awayFrom` is the park the visitor isn't at.
    static func question(itemTitle: String, unlikely: Bool, awayFrom: String?) -> String? {
        let away = awayFrom.map { "ou don't seem to be at \($0)" }
        let item = unlikely ? "e're not sure it shows this item: \(itemTitle)" : nil
        switch (away, item) {
        case let (away?, item?): return "Y\(away), and w\(item). You can use it anyway."
        case let (away?, nil): return "Y\(away). You can use it anyway."
        case let (nil, item?): return "W\(item). You can use it anyway."
        case (nil, nil): return nil
        }
    }
}

/// Gently checks where a photo was taken. Like `PhotoCheck`, it can only ask, never refuse.
enum ParkCheck {
    /// Generous, because hunt items can be well off a trail and mapped trail points up to 420 m apart.
    private static let maxMeters = 400.0

    /// Whether `here` is clearly away from every mapped point of the park, even if it is off by its accuracy.
    static func isAway(park: [CLLocation], from here: CLLocation) -> Bool {
        guard here.horizontalAccuracy >= 0, let nearest = park.map({ $0.distance(from: here) }).min() else { return false }
        return nearest - here.horizontalAccuracy > maxMeters
    }
}

/// Follows the phone's location while the camera is open, so it is ready with the photo.
@MainActor
final class PhoneLocation {
    private let manager = CLLocationManager()

    /// Never asks for permission: the map already does, and a hunt works without it.
    /// An approximate location is too vague to use.
    func start() {
        guard manager.authorizationStatus == .authorizedWhenInUse, manager.accuracyAuthorization == .fullAccuracy else { return }
        manager.startUpdatingLocation()
    }

    /// Where the phone is, or nil if that isn't known.
    func stop() -> CLLocation? {
        manager.stopUpdatingLocation()
        guard manager.accuracyAuthorization == .fullAccuracy, let here = manager.location,
              here.timestamp.timeIntervalSinceNow > -60 else { return nil }
        return here
    }
}
