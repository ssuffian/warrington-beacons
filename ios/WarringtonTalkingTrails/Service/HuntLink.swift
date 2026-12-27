//
//  HuntLink.swift
//  WarringtonTalkingTrails
//

import Foundation

/// Reads the code from an NFC dot's link, or as a visitor types or pastes it.
enum HuntLink {
    private static let allowed = Set("23456789ABCDEFGHJKMNPQRSTUVWXYZ")

    static func parseCode(_ input: String) -> String? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        var candidate = text
        if text.contains("://") {
            guard let url = URL(string: text), let code = codeInLink(url) else { return nil }
            candidate = code
        }
        let code = candidate.filter { !$0.isWhitespace && $0 != "-" }.uppercased()
        return code.count == 5 && code.allSatisfy(allowed.contains) ? code : nil
    }

    static func isDot(_ url: URL) -> Bool {
        url.scheme == "https" && url.host == "trails.warringtoneac.org" && url.path.hasPrefix("/hunt/t")
    }

    private static func codeInLink(_ url: URL) -> String? {
        guard isDot(url), let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.path == "/hunt/t/" else { return nil }
        return parts.queryItems?.first { $0.name == "c" }?.value
    }
}
