import UIKit
import UniformTypeIdentifiers

@objc(ShareViewController)
final class ShareViewController: UIViewController {
    private let statusLabel = UILabel()
    private var capturedURL: URL?
    private var capturedText: String?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        statusLabel.text = "正在读取分享内容…"
        statusLabel.numberOfLines = 0
        statusLabel.textAlignment = .center

        let saveButton = UIButton(type: .system)
        saveButton.setTitle("加入 JobPal 待导入队列", for: .normal)
        saveButton.addTarget(self, action: #selector(save), for: .touchUpInside)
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
        guard let provider = providers.first else { statusLabel.text = "没有可导入的内容"; return }

        if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { [weak self] item, _ in
                DispatchQueue.main.async {
                    self?.capturedURL = item as? URL
                    self?.statusLabel.text = self?.capturedURL?.absoluteString ?? "无法读取网页链接"
                }
            }
        } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { [weak self] item, _ in
                DispatchQueue.main.async {
                    self?.capturedText = item as? String
                    self?.statusLabel.text = self?.capturedText ?? "无法读取文本"
                }
            }
        } else {
            statusLabel.text = "Release A 支持网页链接和文本；图片与 PDF 将在后续版本开放。"
        }
    }

    @objc private func save() {
        guard capturedURL != nil || capturedText != nil else { return }
        do {
            try ExtensionShareQueue.enqueue(url: capturedURL, text: capturedText)
            statusLabel.text = "已加入 JobPal 待导入队列"
            extensionContext?.completeRequest(returningItems: nil)
        } catch {
            statusLabel.text = "保存失败，请重试"
        }
    }

    @objc private func cancel() {
        extensionContext?.cancelRequest(withError: NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError))
    }
}

private struct ExtensionShareItem: Codable {
    var id = UUID()
    var url: URL?
    var text: String?
    var createdAt = Date()
}

private enum ExtensionShareQueue {
    static func enqueue(url: URL?, text: String?) throws {
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.stev.dev.JobPal") else {
            throw CocoaError(.fileNoSuchFile)
        }
        let destination = container.appendingPathComponent("share-import-queue.json")
        let coordinator = NSFileCoordinator(filePresenter: nil)
        var coordinationError: NSError?
        var writeError: Error?
        coordinator.coordinate(writingItemAt: destination, options: .forMerging, error: &coordinationError) { coordinatedURL in
            do {
                let existing = (try? Data(contentsOf: coordinatedURL)).flatMap { try? JSONDecoder().decode([ExtensionShareItem].self, from: $0) } ?? []
                let data = try JSONEncoder().encode(existing + [ExtensionShareItem(url: url, text: text)])
                try data.write(to: destination, options: [.atomic, .completeFileProtection])
            } catch { writeError = error }
        }
        if let error = coordinationError ?? writeError as NSError? { throw error }
    }
}
