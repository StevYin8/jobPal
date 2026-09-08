import Foundation

enum ShareImportQueue {
    static let appGroupIdentifier = "group.com.stev.dev.JobPal"
    private static let queueFileName = "share-import-queue.json"
    private static let attachmentFolderName = "ShareAttachments"
    private static let maximumItems = 50

    static func enqueue(_ item: ShareImportItem) throws {
        _ = try coordinatedUpdate { items in
            guard !items.contains(where: { $0.id == item.id }) else { return }
            guard items.count < maximumItems else { throw CocoaError(.fileWriteOutOfSpace) }
            items.append(item)
        }
    }

    static func read() throws -> [ShareImportItem] {
        try coordinatedUpdate { _ in }
    }

    static func remove(id: UUID) throws {
        _ = try coordinatedUpdate { items in
            items.first(where: { $0.id == id })?.attachments?.forEach { attachment in
                try? FileManager.default.removeItem(at: try attachmentURL(fileName: attachment.fileName))
            }
            items.removeAll { $0.id == id }
        }
    }

    static func attachmentURL(fileName: String) throws -> URL {
        let folder = try containerURL().appendingPathComponent(attachmentFolderName, isDirectory: true)
        if !FileManager.default.fileExists(atPath: folder.path) {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        }
        return folder.appendingPathComponent((fileName as NSString).lastPathComponent)
    }

    @discardableResult
    private static func coordinatedUpdate(_ mutation: (inout [ShareImportItem]) throws -> Void) throws -> [ShareImportItem] {
        let destination = try queueURL()
        let coordinator = NSFileCoordinator(filePresenter: nil)
        var coordinationError: NSError?
        var operationError: Error?
        var result: [ShareImportItem] = []
        coordinator.coordinate(writingItemAt: destination, options: .forMerging, error: &coordinationError) { coordinatedURL in
            do {
                var items = (try? Data(contentsOf: coordinatedURL)).flatMap { try? JSONDecoder().decode([ShareImportItem].self, from: $0) } ?? []
                let cutoff = Date().addingTimeInterval(-7 * 86_400)
                let expired = items.filter { $0.createdAt < cutoff }
                expired.flatMap { $0.attachments ?? [] }.forEach {
                    try? FileManager.default.removeItem(at: try attachmentURL(fileName: $0.fileName))
                }
                items.removeAll { $0.createdAt < cutoff }
                try mutation(&items)
                let data = try JSONEncoder().encode(items)
                try data.write(to: coordinatedURL, options: [.atomic, .completeFileProtection])
                result = items
            } catch {
                operationError = error
            }
        }
        if let error = coordinationError ?? operationError as NSError? { throw error }
        return result
    }

    private static func queueURL() throws -> URL {
        try containerURL().appendingPathComponent(queueFileName)
    }


    private static func containerURL() throws -> URL {
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier) else { throw CocoaError(.fileNoSuchFile) }
        return container
    }
}
