import Foundation

enum AIResumeSaveFormat: String, CaseIterable, Codable {
    case markdown
    case txt
    case pdf

    var displayName: String {
        switch self {
        case .markdown:
            return "Markdown（默认）"
        case .txt:
            return "TXT"
        case .pdf:
            return "PDF（预留）"
        }
    }

    var isAvailable: Bool {
        switch self {
        case .markdown, .txt:
            return true
        case .pdf:
            return false
        }
    }
}

struct AIResumeSaveFormatPolicy {
    static func fileExtension(for format: AIResumeSaveFormat) -> String {
        switch format {
        case .markdown:
            return "md"
        case .txt:
            return "txt"
        case .pdf:
            return "pdf"
        }
    }

    static func fileTypeLabel(for format: AIResumeSaveFormat) -> String {
        switch format {
        case .markdown:
            return "MD"
        case .txt:
            return "TXT"
        case .pdf:
            return "PDF"
        }
    }
}
