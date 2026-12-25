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
        guard let data = try? JSONEncoder().encode(next), write(data, to: progressFile) else { return false }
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
        try? FileManager.default.removeItem(at: folder(hunt))
    }

    func deleteAll() {
        try? FileManager.default.removeItem(at: root)
        progress = HuntProgress()
    }

    private func folder(_ hunt: Hunt) -> URL {
        root.appendingPathComponent("photos").appendingPathComponent(hunt.progressKey)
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
