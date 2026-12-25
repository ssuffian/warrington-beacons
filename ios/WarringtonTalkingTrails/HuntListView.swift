//
//  HuntListView.swift
//  WarringtonTalkingTrails
//

import SwiftUI

/// Screens reached from Trail Tours or a tapped dot.
enum HuntRoute: Hashable {
    case list
    case hunt(String)
    case badge(String)
}

extension View {
    /// `close` adds a Close button, for hunts opened over another screen.
    func huntDestinations(close: (() -> Void)? = nil) -> some View {
        navigationDestination(for: HuntRoute.self) { route in
            Group {
                switch route {
                case .list: HuntListView()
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

/// The card at the top of Trail Tours. Hidden until a hunt is live or a badge was earned.
struct HuntCard: View {
    var body: some View {
        NavigationLink(value: HuntRoute.list) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Scavenger Hunt").font(.headline)
                Text("Find things at a park and earn a badge.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        }
    }
}

struct HuntListView: View {
    @Environment(HuntService.self) private var hunts
    @State private var renaming = false
    @State private var enteringCode = false
    @State private var deleting = false
    @State private var name = ""
    @State private var opened: String?

    var body: some View {
        List {
            Section {
                Text("Find all the items in a hunt to earn its badge.")
                ForEach(hunts.store.progress.badges) { badge in
                    NavigationLink(value: HuntRoute.badge(badge.id)) {
                        HuntBadgeView(badge: badge, name: hunts.store.progress.name, showsHint: true)
                    }
                }
            }
            Section {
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
                            Text("\(hunts.store.progress.foundCount(hunt)) of \(hunt.items.count)")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Section {
                Button("Enter code") { enteringCode = true }
                if !hunts.store.progress.name.isEmpty {
                    Button("Change name (\(hunts.store.progress.name))") {
                        name = hunts.store.progress.name
                        renaming = true
                    }
                    Button("Delete all hunt data", role: .destructive) { deleting = true }
                }
            }
        }
        .navigationBarTitle("Scavenger Hunt", displayMode: .inline)
        .huntMessage()
        .task { await hunts.load() }
        .navigationDestination(item: $opened) { HuntView(huntId: $0) }
        .codeAlert(isPresented: $enteringCode) { opened = $0 }
        .alert("What should we call you?", isPresented: $renaming) {
            TextField("Name", text: $name)
            Button("Save") { hunts.saveName(name) }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Delete all hunt data?", isPresented: $deleting, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { hunts.store.deleteAll() }
        } message: {
            Text("This deletes your name, photos, progress and badges from this phone. It can't be undone.")
        }
    }
}

extension HuntService {
    /// Shortens rather than rejects a long name, and reports a failed save.
    func saveName(_ input: String) {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty, !setName(String(trimmed.prefix(Self.maxName))) { message = "We couldn't save that. Please try again." }
    }
}

extension View {
    /// Asks for a dot's printed code; `onHunt` gets the hunt it belongs to.
    func codeAlert(isPresented: Binding<Bool>, onHunt: @escaping (String) -> Void) -> some View {
        modifier(CodeAlert(isPresented: isPresented, onHunt: onHunt))
    }
}

private struct CodeAlert: ViewModifier {
    @Environment(HuntService.self) private var hunts
    @Binding var isPresented: Bool
    let onHunt: (String) -> Void
    @State private var code = ""

    func body(content: Content) -> some View {
        content.alert("Enter code", isPresented: $isPresented) {
            TextField("Code", text: $code)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
            Button("Enter") {
                let entered = code
                code = ""
                Task {
                    let result = await hunts.redeem(entered)
                    hunts.message = result.message
                    if let hunt = result.hunt { onHunt(hunt.id) }
                }
            }
            Button("Cancel", role: .cancel) { code = "" }
        } message: {
            Text("Type the 5-character code printed beside the NFC dot.")
        }
    }
}
