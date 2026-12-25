//
//  HuntBadgeView.swift
//  WarringtonTalkingTrails
//

import SwiftUI

struct HuntBadgeView: View {
    let badge: HuntBadge
    let name: String
    var showsHint = false

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "rosette")
                .font(.system(size: 56))
                .foregroundStyle(Color(GREEN))
                .accessibilityLabel("Badge")
            Text(badge.name).font(.title3.bold())
            Text(name).font(.title2)
            Text(badge.parkName).font(.headline)
            Text(badge.earnedAt, format: .dateTime.year().month(.wide).day()).font(.subheadline)
            if showsHint { Text("See what you found").font(.subheadline).foregroundStyle(.tint).padding(.top, 4) }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding()
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(GREEN), lineWidth: 3))
        .accessibilityElement(children: .combine)
    }
}

/// What a badge was earned with, so someone else can check it on this phone.
struct HuntBadgeDetailView: View {
    let badgeId: String
    @Environment(HuntService.self) private var hunts

    var body: some View {
        List {
            if let badge = hunts.store.progress.badges.first(where: { $0.id == badgeId }) {
                HuntBadgeView(badge: badge, name: hunts.store.progress.name)
                ForEach(badge.items) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.title).font(.headline).accessibilityAddTraits(.isHeader)
                        Text("\(item.isPhoto ? "Photo taken" : "Dot found") \(item.foundAt.formatted(.dateTime.year().month(.wide).day()))")
                            .font(.caption)
                        if let url = hunts.store.badgePhotoURL(badge, itemId: item.id) {
                            HuntPhoto(url: url, title: item.title)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .navigationBarTitle("Badge", displayMode: .inline)
    }
}
