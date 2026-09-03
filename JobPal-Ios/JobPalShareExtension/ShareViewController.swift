import UIKit
import UniformTypeIdentifiers

@objc(ShareViewController)
final class ShareViewController: UIViewController {
    private let statusLabel = UILabel()
    private let saveButton = UIButton(type: .system)
    private var capturedURL: URL?
    private var capturedText: String?
    private var capturedAttachments: [CapturedAttachment] = []
    private var pendingLoads = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        statusLabel.text = "正在读取分享内容…"
        statusLabel.numberOfLines = 0
        statusLabel.textAlignment = .center

        saveButton.setTitle("加入 JobPal 待导入队列", for: .normal)
        saveButton.addTarget(self, action: #selector(save), for: .touchUpInside)
        saveButton.isEnabled = false
        let cancelButton = UIButton(type: .system)
        cancelButton.setTitle("取消", for: .normal)
        cancelButton.addTarget(self, action: #selector(cancel), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [statusLabel, saveButton, cancelButton])
        stack.axis = .vertical
        stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
        loadSharedContent()
    }

    private func loadSharedContent() {
        let providers = extensionContext?.inputItems
            .compactMap { $0 as? NSExtensionItem }
            .flatMap { $0.attachments ?? [] } ?? []
        guard !providers.isEmpty else { statusLabel.text = "没有可导入的内容"; return }
        pendingLoads = providers.count
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { [weak self] item, _ in
                    DispatchQueue.main.async { self?.capturedURL = item as? URL; self?.finishLoad() }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { [weak self] item, _ in
                    DispatchQueue.main.async { self?.capturedText = item as? String; self?.finishLoad() }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                loadAttachment(provider, type: .image)
            } else if provider.hasItemConformingToTypeIdentifier(UTType.pdf.identifier) {
                loadAttachment(provider, type: .pdf)
            } else {
                finishLoad()
            }
        }
    }

    private func loadAttachment(_ provider: NSItemProvider, type: ExtensionAttachment.Kind) {
        let typeIdentifier = type == .image ? UTType.image.identifier : UTType.pdf.identifier
        provider.loadFileRepresentation(forTypeIdentifier: typeIdentifier) { [weak self] source, _ in
            guard let self else { return }
            var captured: CapturedAttachment?
            if let source {
                let suffix = source.pathExtension.isEmpty ? (type == .image ? "jpg" : "pdf") : source.pathExtension
                let temporary = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).\(suffix)")
                do {
                    try FileManager.default.copyItem(at: source, to: temporary)
                    captured = CapturedAttachment(sourceURL: temporary, kind: type, originalName: provider.suggestedName)
                } catch { captured = nil }
            }
            DispatchQueue.main.async {
                if let captured { self.capturedAttachments.append(captured) }
                self.finishLoad()
            }
        }
    }

    private func finishLoad() {
        pendingLoads = max(0, pendingLoads - 1)
        guard pendingLoads == 0 else { return }
        let parts = [
            capturedURL == nil ? nil : "1 个链接",
            capturedText == nil ? nil : "文本",
            capturedAttachments.isEmpty ? nil : "\(capturedAttachments.count) 个附件"
        ].compactMap { $0 }
        statusLabel.text = parts.isEmpty ? "没有可导入的内容" : "已读取" + parts.joined(separator: "、")
        saveButton.isEnabled = !parts.isEmpty
    }

    @objc private func save() {
        guard capturedURL != nil || capturedText != nil || !capturedAttachments.isEmpty else { return }
        do {
            try ExtensionShareQueue.enqueue(url: capturedURL, text: capturedText, attachments: capturedAttachments)
            statusLabel.text = "已加入 JobPal 待导入队列"
            extensionContext?.completeRequest(returningItems: nil)
        } catch {
            statusLabel.text = "保存失败：附件需小于 20 MB，且待导入项目不能超过 50 项。"
        }
    }

    @objc private func cancel() {
        capturedAttachments.forEach { try? FileManager.default.removeItem(at: $0.sourceURL) }
        extensionContext?.cancelRequest(withError: NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError))
    }
}

private struct CapturedAttachment {
    var sourceURL: URL
    var kind: ExtensionAttachment.Kind
    var originalName: String?
}

private struct ExtensionAttachment: Codable {
    enum Kind: String, Codable { case image, pdf }
    var fileName: String
    var kind: Kind
    var originalName: String?
}

private struct ExtensionShareItem: Codable {
    var id = UUID()
    var url: URL?
    var text: String?
    var attachments: [ExtensionAttachment]?
    var createdAt = Date()
}

private enum ExtensionShareQueue {
    private static let maximumItemBytes: Int64 = 20 * 1_024 * 1_024
    private static let maximumQueueItems = 50

    static func enqueue(url: URL?, text: String?, attachments: [CapturedAttachment]) throws {
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.stev.dev.JobPal") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let destination = container.appendingPathComponent("share-import-queue.json")
        let attachmentFolder = container.appendingPathComponent("ShareAttachments", isDirectory: true)
        if !FileManager.default.fileExists(atPath: attachmentFolder.path) {
            try FileManager.default.createDirectory(at: attachmentFolder, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        }
        var storedAttachments: [ExtensionAttachment] = []
        var committed = false
        defer {
            attachments.forEach { try? FileManager.default.removeItem(at: $0.sourceURL) }
            if !committed {
                storedAttachments.forEach {
                    try? FileManager.default.removeItem(at: attachmentFolder.appendingPathComponent($0.fileName))
                }
            }
        }
        for attachment in attachments {
            let values = try attachment.sourceURL.resourceValues(forKeys: [.fileSizeKey])
            guard Int64(values.fileSize ?? 0) <= maximumItemBytes else { throw CocoaError(.fileWriteOutOfSpace) }
            let suffix = attachment.sourceURL.pathExtension
            let fileName = UUID().uuidString + (suffix.isEmpty ? "" : ".\(suffix)")
            let finalURL = attachmentFolder.appendingPathComponent(fileName)
            let temporaryURL = attachmentFolder.appendingPathComponent(".\(UUID().uuidString).tmp")
            try FileManager.default.copyItem(at: attachment.sourceURL, to: temporaryURL)
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: temporaryURL.path)
            try FileManager.default.moveItem(at: temporaryURL, to: finalURL)
            storedAttachments.append(ExtensionAttachment(fileName: fileName, kind: attachment.kind, originalName: attachment.originalName))
        }

        let coordinator = NSFileCoordinator(filePresenter: nil)
        var coordinationError: NSError?
        var writeError: Error?
        coordinator.coordinate(writingItemAt: destination, options: .forMerging, error: &coordinationError) { coordinatedURL in
            do {
                var existing = (try? Data(contentsOf: coordinatedURL)).flatMap { try? JSONDecoder().decode([ExtensionShareItem].self, from: $0) } ?? []
                let cutoff = Date().addingTimeInterval(-7 * 86_400)
                let expired = existing.filter { $0.createdAt < cutoff }
                expired.flatMap { $0.attachments ?? [] }.forEach { try? FileManager.default.removeItem(at: attachmentFolder.appendingPathComponent($0.fileName)) }
                existing.removeAll { $0.createdAt < cutoff }
                guard existing.count < maximumQueueItems else { throw CocoaError(.fileWriteOutOfSpace) }
                let data = try JSONEncoder().encode(existing + [ExtensionShareItem(url: url, text: text, attachments: storedAttachments)])
                try data.write(to: destination, options: [.atomic, .completeFileProtection])
            } catch { writeError = error }
        }
        if let error = coordinationError ?? writeError as NSError? { throw error }
        committed = true
    }
}
