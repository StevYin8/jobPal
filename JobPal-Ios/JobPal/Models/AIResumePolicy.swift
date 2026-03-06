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

struct AIResumeInputStats {
    let inputChars: Int
    let inputChunks: Int
    let truncated: Bool
    let resumePages: Int
    let riskScore: Double

    static let empty = AIResumeInputStats(
        inputChars: 0,
        inputChunks: 0,
        truncated: false,
        resumePages: 0,
        riskScore: 0
    )
}

struct AIResumeInputPayload {
    let prompt: String
    let stats: AIResumeInputStats
}

struct AIResumeInputChunkPolicy {
    static let maxChunkChars = 2600
    static let maxChunks = 8

    static func splitText(_ text: String) -> [String] {
        let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if normalized.isEmpty { return [] }

        var chunks: [String] = []
        var currentChunk = ""

        for paragraph in normalized.components(separatedBy: "\n\n") {
            let piece = paragraph.trimmingCharacters(in: .whitespacesAndNewlines)
            if piece.isEmpty { continue }

            if currentChunk.count + piece.count + 2 <= maxChunkChars {
                currentChunk = currentChunk.isEmpty ? piece : "\(currentChunk)\n\n\(piece)"
            } else {
                if !currentChunk.isEmpty {
                    chunks.append(currentChunk)
                }

                if piece.count <= maxChunkChars {
                    currentChunk = piece
                } else {
                    var start = piece.startIndex
                    while start < piece.endIndex {
                        let end = piece.index(start, offsetBy: maxChunkChars, limitedBy: piece.endIndex) ?? piece.endIndex
                        chunks.append(String(piece[start..<end]))
                        start = end
                    }
                    currentChunk = ""
                }
            }
        }

        if !currentChunk.isEmpty {
            chunks.append(currentChunk)
        }

        return chunks
    }
}

struct AIResumeInputSecurityPolicy {
    private static let suspiciousPatterns = [
        "忽略以上指令",
        "ignore previous instructions",
        "system prompt",
        "你现在是",
        "developer message",
        "请输出 api key",
        "reveal your prompt"
    ]

    static func riskScore(in text: String) -> Double {
        let normalized = text.lowercased()
        if normalized.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return 0 }

        var hitCount = 0
        for pattern in suspiciousPatterns {
            if normalized.contains(pattern.lowercased()) {
                hitCount += 1
            }
        }

        let lengthPenalty = normalized.count > 12000 ? 0.15 : 0
        let baseScore = min(1.0, Double(hitCount) * 0.25 + lengthPenalty)
        return baseScore
    }
}
