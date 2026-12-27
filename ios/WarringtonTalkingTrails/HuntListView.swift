//
//  HuntListView.swift
//  WarringtonTalkingTrails
//

import SwiftUI

/// Screens reached from the Hunt tab or a tapped dot.
enum HuntRoute: Hashable {
    case hunt(String)
    case badge(String)
}

extension View {
    /// `close` adds a Close button, for hunts opened over another screen.
    func huntDestinations(close: (() -> Void)? = nil) -> some View {
        navigationDestination(for: HuntRoute.self) { route in
            Group {
                switch route {
                case .hunt(let id): HuntView(huntId: id)
                case .badge(let id): HuntBadgeDetailView(badgeId: id)
                }
            }
            .closeButton(close)
        }
    }

    /// Shows a dot, code or saving result over any hunt screen.
    func huntMessage() -> some View { modifier(HuntMessage()) }
}

private struct HuntMessage: ViewModifier {
    @Environment(HuntService.self) private var hunts

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom) {
            if let message = hunts.message {
                Text(message)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(Color(.darkGray), in: RoundedRectangle(cornerRadius: 10))
                    .padding(.horizontal)
                    .padding(.bottom, 8)
                    .task(id: message) {
                        AccessibilityNotification.Announcement(message).post()
                        try? await Task.sleep(for: .seconds(4))
                        if !Task.isCancelled { hunts.message = nil }
                    }
            }
        }
    }
}

private extension View {
    func closeButton(_ close: (() -> Void)?) -> some View {
        toolbar {
            if let close { ToolbarItem(placement: .confirmationAction) { Button("Close", action: close) } }
        }
    }
}

/// A tapped dot's hunt, shown over whatever was open so a tour in progress is not lost.
struct TappedDotView: View {
    let close: () -> Void
    @State private var path: [HuntRoute]

    init(huntId: String?, close: @escaping () -> Void) {
        self.close = close
        _path = State(initialValue: huntId.map { [.hunt($0)] } ?? [])
    }

    var body: some View {
        NavigationStack(path: $path) {
            HuntListView().closeButton(close).huntDestinations(close: close)
        }
    }
}

/// The Hunt tab.
struct HuntTabView: View {
    var body: some View {
        NavigationStack { HuntListView().huntDestinations() }
    }
}

struct HuntListView: View {
    @Environment(HuntService.self) private var hunts
    @State private var deleting = false

    var body: some View {
        List {
            Section {
                Text("Find everything at a park to earn its badge.")
                if hunts.data == nil {
                    ProgressView("Loading hunts").frame(maxWidth: .infinity)
                } else if hunts.activeHunts.isEmpty {
                    Text("There are no hunts right now.")
                }
                ForEach(hunts.activeHunts) { hunt in
                    NavigationLink(value: HuntRoute.hunt(hunt.id)) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(hunt.name).font(.headline)
                            Text(hunt.badge).font(.subheadline)
                            Text("\(hunts.store.progress.foundCount(hunt)) of \(hunt.items.count) found")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if !hunts.store.progress.badges.isEmpty {
                Section("Your badges") {
                    ForEach(hunts.store.progress.badges) { badge in
                        NavigationLink(value: HuntRoute.badge(badge.id)) {
                            HuntBadgeView(badge: badge, showsHint: true)
                        }
                    }
                }
            }
            if !hunts.store.progress.isEmpty {
                Button("Delete all hunt data", role: .destructive) { deleting = true }
            }
        }
        .navigationBarTitle("Scavenger Hunt", displayMode: .inline)
        .huntMessage()
        .task { await hunts.load() }
        .confirmationDialog("Delete all hunt data?", isPresented: $deleting, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { hunts.store.deleteAll() }
        } message: {
            Text("This deletes your photos, progress and badges from this phone. It can't be undone.")
        }
    }
}

extension View {
    /// Asks for a dot's printed code, typed in the hunt `huntId`; `onHunt` gets the hunt it counted for.
    func codeAlert(isPresented: Binding<Bool>, huntId: String, onHunt: @escaping (String) -> Void) -> some View {
        modifier(CodeAlert(isPresented: isPresented, huntId: huntId, onHunt: onHunt))
    }
}

private struct CodeAlert: ViewModifier {
    @Environment(HuntService.self) private var hunts
    @Binding var isPresented: Bool
    let huntId: String
    let onHunt: (String) -> Void
    @State private var code = ""
    /// A code for another park, which is often just a typing mistake.
    @State private var other: (code: String, item: String, park: String, current: String)?

    func body(content: Content) -> some View {
        content.alert("Enter code", isPresented: $isPresented) {
            TextField("Code", text: $code)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
            Button("Enter") {
                let entered = code
                code = ""
                redeem(entered, inHunt: huntId)
            }
            Button("Cancel", role: .cancel) { code = "" }
        } message: {
            Text("Type the 5-character code printed beside the NFC dot.")
        }
        .alert("That code is for another hunt", isPresented: Binding(get: { other != nil }, set: { if !$0 { other = nil } }), presenting: other) { other in
            Button("Count it") { redeem(other.code, inHunt: nil) }
            Button("Type it again") { isPresented = true }
            Button("Cancel", role: .cancel) {}
        } message: { other in
            Text("\(other.code) is for \(other.item) at \(other.park), not \(other.current). Count it for \(other.park), or type the code again?")
        }
    }

    private func redeem(_ entered: String, inHunt: String?) {
        Task {
            let result = await hunts.redeem(entered, inHunt: inHunt)
            if case .otherHunt(let code, let hunt, let item, let current) = result {
                other = (code, item.title, hunt.name, current.name)
                return
            }
            hunts.message = result.message
            if let hunt = result.hunt { onHunt(hunt.id) }
        }
    }
}
