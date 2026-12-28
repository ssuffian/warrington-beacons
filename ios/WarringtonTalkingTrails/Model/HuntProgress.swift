//
//  HuntProgress.swift
//  WarringtonTalkingTrails
//

import Foundation

/// An earned certificate. It stays even if the hunt later changes or is retired.
struct HuntBadge: Codable, Equatable, Identifiable {
    /// The id of the hunt that earned it.
    let id: String
    let name: String
    let location: String
    let parkName: String
    let earnedAt: Date
    let items: [HuntBadgeItem]
}

/// What was found for a badge. `HuntStore` keeps the badge's own copy of each photo.
struct HuntBadgeItem: Codable, Equatable, Identifiable {
    let id: String
    let title: String
    let isPhoto: Bool
    let foundAt: Date
}

/// Everything a visitor has done, kept only on this phone.
struct HuntProgress: Codable, Equatable {
    /// Hunt progress key -> item id -> when it was found.
    var completed: [String: [String: Date]] = [:]
    var badges: [HuntBadge] = []

    var isEmpty: Bool { badges.isEmpty && completed.values.allSatisfy(\.isEmpty) }

    func isFound(_ hunt: Hunt, itemId: String) -> Bool { completed[hunt.progressKey]?[itemId] != nil }

    func foundCount(_ hunt: Hunt) -> Int { hunt.items.filter { isFound(hunt, itemId: $0.id) }.count }

    /// Marks an item found, keeping its first date, and awards the badge if that finishes the hunt.
    mutating func complete(_ hunt: Hunt, itemId: String, now: Date) {
        if !isFound(hunt, itemId: itemId) {
            completed[hunt.progressKey, default: [:]][itemId] = now
        }
        refreshBadge(hunt, now: now)
    }

    mutating func uncomplete(_ hunt: Hunt, itemId: String) {
        completed[hunt.progressKey]?[itemId] = nil
    }

    mutating func startOver(_ hunt: Hunt) {
        for item in hunt.items { completed[hunt.progressKey]?[item.id] = nil }
    }

    /// Awards a finished hunt's badge. Also used on opening, since a Sheet edit can finish a hunt.
    mutating func refreshBadge(_ hunt: Hunt, now: Date) {
        guard !hunt.isPreview, !hunt.items.isEmpty, foundCount(hunt) == hunt.items.count,
              !badges.contains(where: { $0.id == hunt.id }) else { return }
        let items = hunt.items.map {
            HuntBadgeItem(id: $0.id, title: $0.title, isPhoto: $0.isPhoto,
                          foundAt: completed[hunt.progressKey]?[$0.id] ?? now)
        }
        badges.append(HuntBadge(id: hunt.id, name: hunt.badge, location: hunt.location, parkName: hunt.name,
                                earnedAt: now, items: items))
    }
}
