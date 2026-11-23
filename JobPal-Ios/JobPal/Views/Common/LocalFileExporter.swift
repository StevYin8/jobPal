import SwiftUI
import UniformTypeIdentifiers

/// Retains the prepared bytes until the system picker finishes copying them.
final class LocalFileExport: Identifiable {
    let id = UUID()
    let url: URL
    private let directory: URL

    init(data: Data, name: String, type: UTType) throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("JobPal-Export-\(id)", isDirectory: true)
        let safeName = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: "\\", with: "-")
        url = directory.appendingPathComponent(safeName).appendingPathExtension(type.preferredFilenameExtension ?? "dat")
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }

    deinit { try? FileManager.default.removeItem(at: directory) }
}

/// Presents the document controller with UIKit's normal presentation lifecycle.
/// The remote Files controller owns its presentation and completion callbacks.
struct LocalFileExporter: UIViewControllerRepresentable {
    @Binding var export: LocalFileExport?
    let onComplete: (URL?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }
    func makeUIViewController(context: Context) -> PresentationHost {
        let host = PresentationHost()
        host.onAppear = { [weak host, weak coordinator = context.coordinator] in
            if let host { coordinator?.presentIfReady(from: host) }
        }
        return host
    }
    func updateUIViewController(_ host: PresentationHost, context: Context) {
        context.coordinator.parent = self
        context.coordinator.presentIfReady(from: host)
    }

    final class PresentationHost: UIViewController {
        var onAppear: (() -> Void)?
        override func loadView() { view = UIView(); view.backgroundColor = .clear }
        override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); onAppear?() }
    }

    final class Coordinator: NSObject, UIDocumentPickerDelegate, UIAdaptivePresentationControllerDelegate {
        var parent: LocalFileExporter
        private var activeExport: LocalFileExport?
        private weak var picker: UIDocumentPickerViewController?
        private var finishing = false
        init(parent: LocalFileExporter) { self.parent = parent }

        func presentIfReady(from host: UIViewController) {
            guard activeExport == nil, let export = parent.export,
                  host.viewIfLoaded?.window != nil, host.presentedViewController == nil else { return }
            activeExport = export
            finishing = false
            let picker = UIDocumentPickerViewController(forExporting: [export.url], asCopy: true)
            self.picker = picker
            picker.delegate = self
            // Wait until the SwiftUI update (including removal of the preparing
            // row) has completed, and present from a full-sized controller.
            // A zero-sized background host is only the lifecycle bridge.
            DispatchQueue.main.async { [weak self, weak host, picker] in
                guard let self, let host,
                      var presenter = host.view.window?.rootViewController else { return }
                while let presented = presenter.presentedViewController { presenter = presented }
                presenter.present(picker, animated: true) { [weak self, weak picker] in
                    picker?.presentationController?.delegate = self
                }
            }
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { finish(urls.first) }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { finish(nil) }
        func presentationControllerDidDismiss(_ presentationController: UIPresentationController) { finish(nil) }

        private func finish(_ destination: URL?) {
            guard activeExport != nil, !finishing else { return }
            finishing = true
            let complete = { [self] in
                parent.export = nil
                activeExport = nil
                picker = nil
                parent.onComplete(destination)
            }
            if let presenter = picker?.presentingViewController { presenter.dismiss(animated: true, completion: complete) }
            else { complete() }
        }
    }
}
