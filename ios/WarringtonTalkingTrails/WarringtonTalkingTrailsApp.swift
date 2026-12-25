//
//  WarringtonTalkingTrailsApp.swift
//  WarringtonTalkingTrails
//
//  SwiftUI App entry point (replaced the UIKit AppDelegate/SceneDelegate on
//  2026-07-18). The single shared UserData is injected into the environment here;
//  MainView owns the splash/welcome/tab flow.
//

import SwiftUI

@main
struct WarringtonTalkingTrailsApp: App {
    var body: some Scene {
        WindowGroup {
            MainView()
                .environment(UserData.shared)
                .environment(HuntService.shared)
                // onOpenURL also receives the launch URL, so a dot tapped while the app
                // is closed works too.
                .onOpenURL { url in
                    if HuntService.shared.offer(link: url) { return }
                    #if DEBUG
                    // Debug-only: hunt dots and fake beacon detections driven from the command
                    // line (./simulate_hunt.sh; ./simulate_beacon.sh and FakeBeacon).
                    if url.host == "hunt", let query = url.query,
                       let dot = URL(string: "https://trails.warringtoneac.org/hunt/t/?\(query)") {
                        HuntService.shared.offer(link: dot)
                    } else {
                        FakeBeacon.handle(url: url)
                    }
                    #endif
                }
        }
    }
}
