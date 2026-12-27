//
//  HuntView.swift
//  WarringtonTalkingTrails
//

import AVFoundation
import PhotosUI
import SwiftUI

/// One hunt's checklist.
struct HuntView: View {
    let huntId: String

    @Environment(HuntService.self) private var hunts
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var askingName = false
    @State private var enteringCode = false
    @State private var startingOver = false
    @State private var cameraItem: HuntItem?
    @State private var cameraPhoto: (item: HuntItem, image: UIImage)?
    @State private var cameraDenied = false
    @State private var pickerItem: HuntItem?
    @State private var showPicker = false
    @State private var picked: PhotosPickerItem?
    @State private var unsure: (item: HuntItem, jpeg: Data)?
    /// Changes when a photo does, since a retaken photo keeps its file name.
    @State private var photoVersion = 0
    @State private var opened: String?

    private var progress: HuntProgress { hunts.store.progress }
    private var hunt: Hunt? { hunts.hunt(id: huntId) }

    var body: some View {
        List {
            if let hunt {
                if !hunt.isPreview, let badge = progress.badges.first(where: { $0.id == hunt.id }) {
                    NavigationLink(value: HuntRoute.badge(badge.id)) {
                        HuntBadgeView(badge: badge, name: progress.name, showsHint: true)
                    }
                }
                Section {
                    ForEach(hunt.items) { item in row(hunt, item) }
                } header: {
                    Text("\(hunt.isPreview ? "Preview: " : "")\(progress.foundCount(hunt)) of \(hunt.items.count) found")
                        .font(.title3.bold())
                        .foregroundStyle(.primary)
                        .textCase(nil)
                }
                Button("Start over") { startingOver = true }
                    .disabled(progress.foundCount(hunt) == 0)
            } else if hunts.data == nil {
                ProgressView("Loading hunts").frame(maxWidth: .infinity)
            } else {
                Text("This hunt has ended.")
            }
        }
        .navigationBarTitle(hunt?.name ?? "Scavenger Hunt", displayMode: .inline)
        .huntMessage()
        .task {
            await hunts.load()
            hunts.opened(huntId)
            askingName = progress.name.isEmpty && hunt != nil
        }
        .onChange(of: progress.name) { _, name in if name.isEmpty { dismiss() } }
        .navigationDestination(item: $opened) { HuntView(huntId: $0) }
        .alert("What should we call you?", isPresented: $askingName) {
            TextField("Name", text: $name)
            Button("Save") {
                hunts.saveName(name)
                if progress.name.isEmpty { dismiss() }
            }
            Button("Cancel", role: .cancel) {
                hunts.cancelName()
                dismiss()
            }
        } message: {
            Text("Your name goes on your badge and stays on this phone.")
        }
        .codeAlert(isPresented: $enteringCode) { if $0 != huntId { opened = $0 } }
        .confirmationDialog("Start over?", isPresented: $startingOver, titleVisibility: .visible) {
            Button("Start over", role: .destructive) {
                if let hunt, !hunts.startOver(hunt) { hunts.message = "We couldn't save that. Please try again." }
            }
        } message: {
            Text("This clears your progress and photos for \(hunt?.name ?? ""). You keep any badge you earned, with its photos.")
        }
        .alert("Use this photo?", isPresented: Binding(get: { unsure != nil }, set: { if !$0 { unsure = nil } }), presenting: unsure) { photo in
            Button("Use photo") { save(photo.item, photo.jpeg) }
            Button("Try again", role: .cancel) {}
        } message: { photo in
            Text("We're not sure it shows this item: \(photo.item.title). You can use it anyway.")
        }
        .alert("Camera access is off", isPresented: $cameraDenied) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Turn on the camera in Settings, or choose a photo instead.")
        }
        // Waits for the camera to close, since iOS can drop an alert shown before then.
        .fullScreenCover(item: $cameraItem, onDismiss: {
            guard let photo = cameraPhoto else { return }
            cameraPhoto = nil
            Task { await check(photo.image, for: photo.item) }
        }) { item in
            CameraPicker { image in
                if let image { cameraPhoto = (item, image) }
                cameraItem = nil
            }
            .ignoresSafeArea()
        }
        .photosPicker(isPresented: $showPicker, selection: $picked, matching: .images)
        .onChange(of: picked) { _, selection in
            guard let selection, let item = pickerItem else { return }
            picked = nil
            Task {
                guard let data = try? await selection.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
                    hunts.message = photoFailed
                    return
                }
                await check(image, for: item)
            }
        }
    }

    private let photoFailed = "We couldn't save that photo. Please try again."

    @ViewBuilder
    private func row(_ hunt: Hunt, _ item: HuntItem) -> some View {
        let found = progress.isFound(hunt, itemId: item.id)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: found ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                VStack(alignment: .leading) {
                    Text(item.title).font(.headline)
                    Text(found ? "Found" : "Not found yet").font(.caption)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Text(item.instructions)
            if item.isPhoto {
                if let url = hunts.store.photoURL(hunt, itemId: item.id) {
                    HuntPhoto(url: url, title: item.title, maxHeight: 220).id(photoVersion)
                }
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button(found ? "Retake photo" : "Take photo") { openCamera(item) }
                }
                Button("Choose photo") {
                    pickerItem = item
                    showPicker = true
                }
                if found {
                    Button("Remove photo") {
                        if !hunts.removePhoto(hunt, itemId: item.id) { hunts.message = "We couldn't save that. Please try again." }
                    }
                }
            } else if !found {
                Text("Hold your phone against the dot. If a notification appears, tap it.")
                Button("Enter code") { enteringCode = true }
            }
        }
        .buttonStyle(.bordered)
        .padding(.vertical, 6)
    }

    private func openCamera(_ item: HuntItem) {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .denied, .restricted: cameraDenied = true
        default: cameraItem = item
        }
    }

    private func check(_ image: UIImage, for item: HuntItem) async {
        guard let jpeg = await Task.detached(operation: { image.huntJPEG() }).value else {
            hunts.message = photoFailed
            return
        }
        let labels = PhotoCheck.canCheck(item.lookFor) ? await PhotoCheck.labels(in: jpeg) : nil
        if PhotoCheck.isUnsure(item.lookFor, found: labels) {
            unsure = (item, jpeg)
        } else {
            save(item, jpeg)
        }
    }

    private func save(_ item: HuntItem, _ jpeg: Data) {
        guard let hunt, hunts.savePhoto(hunt, itemId: item.id, jpeg: jpeg) else {
            hunts.message = photoFailed
            return
        }
        photoVersion += 1
    }
}

struct HuntPhoto: View {
    let url: URL
    let title: String
    var maxHeight: CGFloat?

    var body: some View {
        if let image = UIImage(contentsOfFile: url.path) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxHeight: maxHeight)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .accessibilityLabel("Photo for \(title)")
        }
    }
}

private extension UIImage {
    /// Shrinks to 1600 pixels. Re-encoding also drops the photo's location and other embedded details.
    func huntJPEG() -> Data? {
        let scale = min(1, 1600 / max(size.width * self.scale, size.height * self.scale, 1))
        let target = CGSize(width: size.width * self.scale * scale, height: size.height * self.scale * scale)
        guard target.width >= 1, target.height >= 1 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format)
            .jpegData(withCompressionQuality: 0.8) { _ in draw(in: CGRect(origin: .zero, size: target)) }
    }
}
