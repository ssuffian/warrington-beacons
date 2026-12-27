//
//  PhotoCheck.swift
//  WarringtonTalkingTrails
//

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
