import Foundation

enum ShareImportQueue {
    static let appGroupIdentifier = "group.com.stev.dev.JobPal"
    private static let queueFileName = "share-import-queue.json"

    static func enqueue(_ item: ShareImportItem) throws {
        var items = try read()
        guard !items.contains(where: { $0.id == item.id }) else { return }
        items.append(item)
        try write(items)
    }

    static func read() throws -> [ShareImportItem] {
        let url = try queueURL()
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        return try JSONDecoder().decode([ShareImportItem].self, from: Data(contentsOf: url))
    }

    static func remove(id: UUID) throws {
        try write(try read().filter { $0.id != id })
    }

    private static func write(_ items: [ShareImportItem]) throws {
        let destination = try queueURL()
        let temporary = destination.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).tmp")
        let data = try JSONEncoder().encode(items)
        try data.write(to: temporary, options: [.atomic, .completeFileProtection])
        _ = try FileManager.default.replaceItemAt(destination, withItemAt: temporary, backupItemName: nil, options: [])
    }

    private static func queueURL() throws -> URL {
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier) else {
            throw CocoaError(.fileNoSuchFile)
        }
        let url = container.appendingPathComponent(queueFileName)
        if !FileManager.default.fileExists(atPath: url.path) {
            try Data("[]".utf8).write(to: url, options: [.atomic, .completeFileProtection])
        }
        return url
    }
}
