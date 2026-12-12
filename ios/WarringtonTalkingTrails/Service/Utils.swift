//
//  Utils.swift
//  Lions Pride
//
//  Created by Kevin Grainer on 6/19/20.
//  Copyright © 2020 Chariot Solutions. All rights reserved.
//

import Foundation
import SwiftUI

let BASE_URL_STRING = getBaseUrlString()
let API_MAJOR_VERSION = "v5"
let TRAILS_DATA_URL_STRING = getApiUrlString(resource: "trails.json")
let TRAILS_KML_URL_STRING = getApiUrlString(resource: "talking-trails.kml")

func getBaseUrlString() -> String {
    guard let configurationUrlString = Bundle.main.object(forInfoDictionaryKey: "base_url_string") as? String else {
        fatalError("base_url_string configuration value missing")
    }
    
    return configurationUrlString
}

func getApiUrlString(
    baseUrlString: String = BASE_URL_STRING,
    version: String = API_MAJOR_VERSION,
    resource: String
) -> String {
    let base = baseUrlString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    return "\(base)/api/\(version)/\(resource)"
}

func getUrl(_ urlString: String) -> URL {
    guard let url = URL(string: urlString) else {
        fatalError("cannot parse url")
    }
    return url
}

let APP_STORE_URL = URL(string: "https://apps.apple.com/app/id1532727572")!

/// Asks visitors to update when the server publishes a newer data API than this
/// build reads (server/api/versions.json `currentVersion`). Asks once per version.
enum UpdateCheck {
    static let dismissedKey = "dismissed_update_api_version"

    struct VersionIndex: Decodable {
        let currentVersion: Int
    }

    static var appVersion: Int { Int(API_MAJOR_VERSION.dropFirst()) ?? 0 }

    static func shouldPrompt(appVersion: Int, currentVersion: Int, dismissedVersion: Int) -> Bool {
        currentVersion > appVersion && currentVersion > dismissedVersion
    }

    /// Calls `completion` on the main thread with the newer version when a prompt
    /// is due. A failed check (offline, server error) never prompts.
    static func check(baseUrlString: String = BASE_URL_STRING, defaults: UserDefaults = .standard,
                      completion: @escaping (Int) -> Void) {
        let base = baseUrlString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(base)/api/versions.json") else { return }
        URLSession.shared.dataTask(with: url) { data, _, _ in
            guard let data, let index = try? JSONDecoder().decode(VersionIndex.self, from: data),
                  shouldPrompt(appVersion: appVersion, currentVersion: index.currentVersion,
                               dismissedVersion: defaults.integer(forKey: dismissedKey)) else { return }
            DispatchQueue.main.async { completion(index.currentVersion) }
        }.resume()
    }

    static func dismiss(_ version: Int, defaults: UserDefaults = .standard) {
        defaults.set(version, forKey: dismissedKey)
    }
}
