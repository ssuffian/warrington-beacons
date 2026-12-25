//
//  LandmarkListView.swift
//  WarringtonTalkingTrails
//
//  Created by Kevin Grainer on 4/6/20.
//  Copyright © 2020 Chariot Solutions. All rights reserved.
//

import SwiftUI

struct TrailListView: View {
    
    @Environment(UserData.self) var userData
    @Environment(HuntService.self) private var hunts
    /// Hunt screens on top of the list, set when a dot is tapped.
    @Binding var huntPath: [HuntRoute]
    @State var trailDetailsView = false
    
    var body: some View {
        @Bindable var userData = userData   // enables $userData bindings from @Environment
        _ = userData.initialized            // re-render when trail data finishes loading (@Observable)
        return NavigationStack(path: $huntPath) {
                VStack(spacing: 0) {
                    Text("Choose a trail for step-by-step directions and information about points of interest along the way.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                    Rectangle()
                        .fill(Color(YELLOW))
                        .frame(height: 4)
                        .padding(.horizontal, 20)
                    List {
                        if !hunts.activeHunts.isEmpty || !hunts.store.progress.badges.isEmpty { HuntCard() }
                        ForEach(landmarkService.getTrails()) { trail in

                            Button(action: {
                                self.userData.prepareTrailTour(trail: trail, preferredLandmark: self.userData.nearbyLandmark)
                                self.trailDetailsView = true
                            }) {
                                TrailRowView(trail: trail)
                            }
                            .buttonStyle(.plain)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(trailAccessibilityLabel(for: trail))
                            .accessibilityHint("Opens trail details")
                        }
                    }.navigationBarTitle(Text("Trail Tours"), displayMode: .inline)
                }
                // Programmatic push of the trail detail screen. Two triggers, same
                // destination: a row tap (trailDetailsView), and the cross-tab launch
                // from tapping a trailhead on the park map (forceStartTour).
                .huntDestinations()
                .task { await hunts.load() }
                .navigationDestination(isPresented: self.$trailDetailsView) {
                    TrailDetailsView().environment(self.userData)
                }
                .navigationDestination(isPresented: $userData.forceStartTour) {
                    TrailDetailsView().environment(self.userData)
                }
        }
    }

    private func trailAccessibilityLabel(for trail: Trail) -> String {
        let count = MapService.getLandmarksOnTrail(trail: trail).count
        return "\(trail.name), \(trail.trailDistanceDescription), \(count) points of interest"
    }
}

struct LandmarksList_Previews: PreviewProvider {
    static var previews: some View {
        TrailListView(huntPath: .constant([])).environment(UserData.shared).environment(HuntService.shared)
    }
}
