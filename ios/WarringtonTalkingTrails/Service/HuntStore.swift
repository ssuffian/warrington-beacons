//
//  HuntStore.swift
//  WarringtonTalkingTrails
//

import Foundation
import Observation

/// Saves hunt progress and photos in a folder that is never backed up: the app
/// promises these stay on this phone. (UserDefaults would be backed up.)
@Observable
final class HuntStore {
    private(set) var progress: HuntProgress
    @ObservationIgnored private let root: URL
    private var photos: URL { root.appendingPathComponent("photos") }
    private var progressFile: URL { root.appendingPathComponent("progress.json") }

    init(root: URL) {
        self.root = root
        let saved = try? Data(contentsOf: root.appendingPathComponent("progress.json"))
        progress = saved.flatMap { try? JSONDecoder().decode(HuntProgress.self, from: $0) } ?? HuntProgress()
    }

    /// Applies and saves a change. Returns false, changing nothing, if it cannot be saved.
    @discardableResult
    func update(_ change: (inout HuntProgress) -> Void) -> Bool {
        var next = progress
        change(&next)
        if next == progress { return true }
        let earned = next.badges.filter { !progress.badges.contains($0) }
        guard earned.allSatisfy(keepPhotos), let data = try? JSONEncoder().encode(next), write(data, to: progressFile) else { return false }
        progress = next
        return true
    }

    func savePhoto(_ hunt: Hunt, itemId: String, jpeg: Data) -> Bool {
        write(jpeg, to: path(hunt, itemId))
    }

    func photoURL(_ hunt: Hunt, itemId: String) -> URL? {
        let url = path(hunt, itemId)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func deletePhoto(_ hunt: Hunt, itemId: String) {
        try? FileManager.default.removeItem(at: path(hunt, itemId))
    }

    func deletePhotos(_ hunt: Hunt) {
        for item in hunt.items { deletePhoto(hunt, itemId: item.id) }
    }

    /// The photo as it was when the badge was earned.
    func badgePhotoURL(_ badge: HuntBadge, itemId: String) -> URL? {
        let url = badgePath(badge, itemId)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// Copies a new badge's photos, so starting over or retaking one leaves the badge's proof alone.
    private func keepPhotos(_ badge: HuntBadge) -> Bool {
        badge.items.filter(\.isPhoto).allSatisfy { item in
            let photo = photos.appendingPathComponent(badge.location).appendingPathComponent("\(item.id).jpg")
            guard FileManager.default.fileExists(atPath: photo.path) else { return true }
            guard let data = try? Data(contentsOf: photo) else { return false }
            return write(data, to: badgePath(badge, item.id))
        }
    }

    private func badgePath(_ badge: HuntBadge, _ itemId: String) -> URL {
        photos.appendingPathComponent("badge.\(badge.id)").appendingPathComponent("\(itemId).jpg")
    }

    func deleteAll() {
        try? FileManager.default.removeItem(at: root)
        progress = HuntProgress()
    }

    private func folder(_ hunt: Hunt) -> URL {
        photos.appendingPathComponent(hunt.progressKey)
    }

    private func path(_ hunt: Hunt, _ itemId: String) -> URL {
        folder(hunt).appendingPathComponent("\(itemId).jpg")
    }

    private func write(_ data: Data, to url: URL) -> Bool {
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var folder = root
            try folder.setResourceValues(values)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}
