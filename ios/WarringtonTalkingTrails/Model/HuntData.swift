//
//  HuntData.swift
//  WarringtonTalkingTrails
//
//  Scavenger hunts from server/api/hunt/v1/hunts.json, generated from the master
//  Sheet. The Android app's org.warringtontownship.parks.android.hunt package
//  follows the same rules; change both together.
//

import Foundation

/// One thing to find. Any photo completes a photo item; an NFC item needs one of its codes.
struct HuntItem: Codable, Equatable, Identifiable {
    let id: String
    let title: String
    let instructions: String
    let type: String
    let codes: [String]

    var isPhoto: Bool { type == "photo" }
}

struct Hunt: Codable, Equatable {
    let location: String
    let name: String
    let status: String
    var items: [HuntItem]

    /// Draft hunts open only from a dot or code, so staff can test them before they go live.
    var isPreview: Bool { status != "Active" }

    /// Preview progress is kept apart, so going live starts everyone clean.
    var progressKey: String { isPreview ? "preview.\(location)" : location }
}

struct HuntData: Codable, Equatable {
    let hunts: [Hunt]

    func find(code: String) -> (Hunt, HuntItem)? {
        for hunt in hunts {
            if let item = hunt.items.first(where: { $0.codes.contains(code) }) { return (hunt, item) }
        }
        return nil
    }
}
