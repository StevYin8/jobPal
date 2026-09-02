import Foundation
import UIKit
import PDFKit

enum ShareImportContentExtractor {
    static func text(for item: ShareImportItem) -> String? {
        var parts: [String] = []
        if let text = item.text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty { parts.append(text) }
        for attachment in item.attachments ?? [] {
            guard let url = try? ShareImportQueue.attachmentURL(fileName: attachment.fileName) else { continue }
            switch attachment.kind {
            case .image:
                if let image = UIImage(contentsOfFile: url.path), let text = ImageTextExtractor.shared.extractText(from: image), !text.isEmpty { parts.append(text) }
            case .pdf:
                if let text = PDFDocument(url: url)?.page(at: 0)?.string?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty { parts.append(text) }
            }
        }
        return parts.isEmpty ? nil : parts.joined(separator: "\n\n")
    }
}
