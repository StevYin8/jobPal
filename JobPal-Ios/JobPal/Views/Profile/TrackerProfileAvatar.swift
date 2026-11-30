import AVFoundation
import ImageIO
import PhotosUI
import SwiftUI

struct TrackerProfileAvatar: View {
    let data: Data?
    var size: CGFloat = 72

    var body: some View {
        Group {
            if let data, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
                    .accessibilityLabel("tracker.design.avatar.current".localized)
            } else {
                Image(systemName: "person")
                    .font(.system(size: size * 0.43, weight: .medium))
                    .foregroundStyle(TrackerLayout.blue)
                    .accessibilityHidden(true)
            }
        }
        .frame(width: size, height: size)
        .background(TrackerLayout.paper, in: Circle())
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(TrackerLayout.divider))
    }
}

struct TrackerAvatarEditor: View {
    @Binding var data: Data?
    @Binding var isLoading: Bool
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.openURL) private var openURL
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var showsCamera = false
    @State private var issue: CameraIssue?
    @State private var failedPhoto = false

    private enum CameraIssue: String, Identifiable {
        case unavailable, denied
        var id: String { rawValue }
        var message: String { "tracker.design.avatar.\(rawValue)".localized }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            let infoLayout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                : AnyLayout(HStackLayout(spacing: 12))
            infoLayout {
                TrackerProfileAvatar(data: data)
                VStack(alignment: .leading, spacing: 4) {
                    Text("job.intention.card.title".localized)
                        .font(.title2.bold()).foregroundStyle(TrackerLayout.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text("tracker.design.avatar.help".localized)
                        .font(.footnote).foregroundStyle(TrackerLayout.label)
                    if data != nil {
                        Button("tracker.design.avatar.remove".localized) { data = nil; failedPhoto = false }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(TrackerLayout.blue)
                            .frame(minHeight: 44)
                            .disabled(isLoading)
                            .accessibilityIdentifier("tracker.avatar.remove")
                    }
                }
                Spacer(minLength: 0)
            }
            let actionsLayout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 8))
                : AnyLayout(HStackLayout(spacing: 8))
            actionsLayout {
                Button(action: requestCamera) {
                    actionLabel("tracker.design.avatar.camera", symbol: "camera")
                }
                .accessibilityIdentifier("tracker.avatar.camera")
                PhotosPicker(selection: $selectedPhoto, matching: .images) {
                    actionLabel("tracker.design.avatar.library", symbol: "photo.on.rectangle")
                }
                .accessibilityIdentifier("tracker.avatar.library")
            }
            .buttonStyle(TrackerPressStyle())
            .disabled(isLoading)
            if isLoading {
                ProgressView().accessibilityLabel("tracker.design.avatar.loading".localized)
            } else if failedPhoto {
                Label("tracker.design.avatar.invalid".localized, systemImage: "exclamationmark.circle")
                    .font(.footnote).foregroundStyle(TrackerLayout.color("864516", dark: "FFD5A6"))
            }
        }
        .padding(15)
        .background {
            RoundedRectangle(cornerRadius: 20)
                .fill(LinearGradient(colors: [TrackerLayout.panel, TrackerLayout.paper],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(TrackerLayout.divider).allowsHitTesting(false))
        .task(id: selectedPhoto) {
            guard let selectedPhoto else { return }
            isLoading = true
            failedPhoto = false
            defer {
                if self.selectedPhoto == selectedPhoto {
                    self.selectedPhoto = nil
                    isLoading = false
                }
            }
            do {
                guard let source = try await selectedPhoto.loadTransferable(type: Data.self),
                      let processed = TrackerAvatarImage.album(source) else {
                    if !Task.isCancelled { failedPhoto = true }
                    return
                }
                if !Task.isCancelled { data = processed }
            } catch {
                if !Task.isCancelled { failedPhoto = true }
            }
        }
        .fullScreenCover(isPresented: $showsCamera) {
            TrackerAvatarCamera { image in
                showsCamera = false
                guard let image else { return }
                if let processed = TrackerAvatarImage.square(image) {
                    data = processed
                    failedPhoto = false
                } else {
                    failedPhoto = true
                }
            }
            .ignoresSafeArea()
        }
        .alert(item: $issue) { value in
            if value == .denied {
                return Alert(title: Text(value.message),
                             primaryButton: .default(Text("tracker.design.avatar.settings".localized)) {
                                 if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                             },
                             secondaryButton: .cancel(Text("common.cancel".localized)))
            }
            return Alert(title: Text(value.message), dismissButton: .default(Text("common.ok".localized)))
        }
    }

    private func actionLabel(_ title: String, symbol: String) -> some View {
        Label(title.localized, systemImage: symbol)
            .font(.footnote.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(TrackerLayout.blue)
            .padding(.horizontal, 6).padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 44)
            .modifier(TrackerPaper(radius: 13))
    }

    private func requestCamera() {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            issue = .unavailable
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: showsCamera = true
        case .notDetermined:
            Task {
                if await AVCaptureDevice.requestAccess(for: .video) { showsCamera = true }
                else { issue = .denied }
            }
        default: issue = .denied
        }
    }
}

private enum TrackerAvatarImage {
    static func album(_ data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1536
              ] as CFDictionary) else { return nil }
        return square(UIImage(cgImage: image))
    }

    static func square(_ image: UIImage) -> Data? {
        let side = min(image.size.width, image.size.height)
        guard side > 0 else { return nil }
        let target = CGSize(width: 384, height: 384)
        let scale = target.width / side
        let destination = CGRect(x: (target.width - image.size.width * scale) / 2,
                                 y: (target.height - image.size.height * scale) / 2,
                                 width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: target, format: format).jpegData(withCompressionQuality: 0.87) { context in
            context.cgContext.setFillColor(UIColor.white.cgColor)
            context.cgContext.fill(CGRect(origin: .zero, size: target))
            image.draw(in: destination)
        }
    }
}

private struct TrackerAvatarCamera: UIViewControllerRepresentable {
    let finish: (UIImage?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(finish: finish) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.mediaTypes = ["public.image"]
        picker.cameraCaptureMode = .photo
        if UIImagePickerController.isCameraDeviceAvailable(.front) { picker.cameraDevice = .front }
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let finish: (UIImage?) -> Void
        init(finish: @escaping (UIImage?) -> Void) { self.finish = finish }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            finish(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { finish(nil) }
    }
}
