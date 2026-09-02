import Foundation

struct ShareImportItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var url: URL?
    var text: String?
    var attachments: [ShareImportAttachment]?
    var createdAt: Date = Date()
}

struct ShareImportAttachment: Codable, Equatable {
    enum Kind: String, Codable { case image, pdf }
    var fileName: String
    var kind: Kind
    var originalName: String?
}
