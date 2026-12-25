//
//  HuntProgress.swift
//  WarringtonTalkingTrails
//

import Foundation

/// An earned certificate. It stays even if the hunt later changes or is retired.
struct HuntBadge: Codable, Equatable {
    let location: String
    let parkName: String
    let earnedAt: Date
}

/// Everything a visitor has done, kept only on this phone.
struct HuntProgress: Codable, Equatable {
    var name = ""
    /// Hunt progress key -> item id -> when it was found.
    var completed: [String: [String: Date]] = [:]
    var badges: [HuntBadge] = []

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
        completed[hunt.progressKey] = nil
    }

    /// Awards a finished hunt's badge. Also used on opening, since a Sheet edit can finish a hunt.
    mutating func refreshBadge(_ hunt: Hunt, now: Date) {
        guard !hunt.isPreview, !hunt.items.isEmpty, foundCount(hunt) == hunt.items.count,
              !badges.contains(where: { $0.location == hunt.location }) else { return }
        badges.append(HuntBadge(location: hunt.location, parkName: hunt.name, earnedAt: now))
    }
}
