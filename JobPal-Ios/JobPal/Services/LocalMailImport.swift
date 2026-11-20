import Foundation
import CryptoKit

/// A real local source, never an authenticated mailbox or network connection.
enum LocalMailImport {
    static let sourceID = UUID(uuidString: "428486DC-5911-4CF6-8ED0-505748C0E90B")!
    static let maximumBytes = 5 * 1024 * 1024

    enum Failure: String, LocalizedError {
        case tooLarge, invalid, missingDate, unreadable
        var errorDescription: String? { ("mail.local.error." + rawValue).localized }
    }

    static func read(_ url: URL) throws -> MailMessageEnvelope {
        guard url.isFileURL, url.pathExtension.lowercased() == "eml" else { throw Failure.invalid }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            var data = Data()
            while let chunk = try handle.read(upToCount: min(65_536, maximumBytes + 1 - data.count)), !chunk.isEmpty {
                data.append(chunk)
                guard data.count <= maximumBytes else { throw Failure.tooLarge }
            }
            return try parse(data)
        } catch let error as Failure { throw error }
        catch { throw Failure.unreadable }
    }

    static func parse(_ data: Data) throws -> MailMessageEnvelope {
        guard data.count <= maximumBytes else { throw Failure.tooLarge }
        guard !data.isEmpty, !data.contains(0) else { throw Failure.invalid }
        // Normalize LF-only exports without decoding body bytes as UTF-8 first.
        var normalized = Data(); normalized.reserveCapacity(data.count)
        var previous: UInt8 = 0
        for byte in data {
            if byte == 10 && previous != 13 { normalized.append(13) }
            normalized.append(byte); previous = byte
        }
        let decoded = MailMIME.body(normalized)
        guard let sender = decoded.headers["from"], !sender.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              decoded.headers["content-type"]?.lowercased().hasPrefix("message/") != true else { throw Failure.invalid }
        guard let rawDate = decoded.headers["date"], let date = date(rawDate) else { throw Failure.missingDate }
        let from = header(sender)
        let subject = header(decoded.headers["subject"] ?? "")
        let rfcID = decoded.headers["message-id"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        let validID = rfcID.flatMap { $0.hasPrefix("<") && $0.hasSuffix(">") && $0.contains("@") ? $0 : nil }
        let identity = validID.map { Data(($0 + "\n" + sender.lowercased()).utf8) } ?? normalized
        let digest = SHA256.hash(data: identity).map { String(format: "%02x", $0) }.joined()
        return MailMessageEnvelope(immutableMessageID: digest, internetMessageID: validID, sender: from,
            subject: subject, receivedAt: date, bodyText: decoded.text, bodyHTML: nil, links: [], folder: nil)
    }

    private static func header(_ value: String) -> String {
        // MIME splits headers as Latin-1 to preserve bytes. RFC 6532 permits
        // literal UTF-8 headers too, including pasted Chinese sender/subject.
        let utf8 = value.data(using: .isoLatin1).flatMap { String(data: $0, encoding: .utf8) }
        return MailMIME.decodeHeader(utf8 ?? value)
    }

    private static func date(_ value: String) -> Date? {
        let clean = value.replacingOccurrences(of: #"\([^)]*\)"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.isLenient = false
        for format in ["EEE, d MMM yyyy HH:mm:ss Z", "d MMM yyyy HH:mm:ss Z", "EEE, d MMM yyyy HH:mm Z", "d MMM yyyy HH:mm Z"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: clean) { return date }
        }
        return nil
    }

    static func candidate(_ message: MailMessageEnvelope, jobs: [Job]) -> PendingMailCandidate {
        let classification = MailRuleEngine.classify(message)
        let match = ApplicationMailMatcher.bestMatch(classification: classification, message: message, jobs: jobs)
        return PendingMailCandidate(mailConnectionID: sourceID, sourceLineageID: sourceID, provider: .localFile,
            immutableMessageID: message.immutableMessageID,
            sourceMessageHash: SourceMessageHasher.hash(provider: .localFile, stableAccountID: sourceID.uuidString, immutableMessageID: message.immutableMessageID),
            receivedAt: message.receivedAt, senderDisplay: message.sender, subjectDisplay: message.subject,
            summary: classification.summary, suggestedEventType: classification.eventType ?? .note,
            suggestedApplicationID: match.jobID, suggestedCompany: classification.company, suggestedPosition: classification.position,
            suggestedOccurredAt: message.receivedAt, suggestedDueAt: classification.dueAt,
            classificationConfidence: classification.confidence, matchConfidence: match.confidence)
    }
}
