import Foundation

struct ShareImportItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var url: URL?
    var text: String?
    var createdAt: Date = Date()
}

