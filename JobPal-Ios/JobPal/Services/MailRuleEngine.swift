import Foundation
import CryptoKit

enum MailRuleEngine {
    static let ruleVersion = "2026.09.1"

    private struct Rule {
        var type: ApplicationEventType
        var weight: Double
        var terms: [String]
    }

    private static let rules: [Rule] = [
        Rule(type: .offer, weight: 0.98, terms: ["offer letter", "job offer", "employment offer", "录用通知", "录取通知", "聘用通知"]),
        Rule(type: .rejected, weight: 0.96, terms: ["not moving forward", "other candidates", "unsuccessful", "regret to inform", "不予录用", "未能通过", "很遗憾", "不再推进"]),
        Rule(type: .withdrawn, weight: 0.94, terms: ["position has been closed", "role has been filled", "job closed", "职位已关闭", "岗位已关闭", "招聘终止"]),
        Rule(type: .finalRound, weight: 0.93, terms: ["final interview", "final round", "终面", "最终面试"]),
        Rule(type: .interview, weight: 0.91, terms: ["interview invitation", "schedule an interview", "interview confirmation", "面试邀请", "安排面试", "面试通知"]),
        Rule(type: .interviewRescheduled, weight: 0.92, terms: ["interview rescheduled", "reschedule your interview", "面试改期", "调整面试时间"]),
        Rule(type: .recruiterScreen, weight: 0.88, terms: ["recruiter call", "phone screen", "introductory call", "hr沟通", "招聘沟通", "电话初筛"]),
        Rule(type: .assessment, weight: 0.90, terms: ["online assessment", "coding challenge", "take-home", "written test", "在线测评", "笔试", "测评邀请", "在线测试"]),
        Rule(type: .applied, weight: 0.90, terms: ["application received", "thank you for applying", "application confirmation", "已收到您的申请", "投递成功", "申请已提交", "感谢您申请"])
    ]

    private static let atsDomains = [
        "greenhouse.io", "lever.co", "myworkdayjobs.com", "workday.com", "ashbyhq.com",
        "smartrecruiters.com", "icims.com", "successfactors.com", "oraclecloud.com", "hirevue.com"
    ]

    static func classify(_ message: MailMessageEnvelope) -> MailClassification {
        let normalized = normalize([message.subject, message.sender, message.bodyText].joined(separator: "\n"))
        let matched = rules
            .compactMap { rule -> (Rule, Int)? in
                let count = rule.terms.reduce(0) { $0 + (normalized.contains(normalize($1)) ? 1 : 0) }
                return count > 0 ? (rule, count) : nil
            }
            .max { lhs, rhs in
                let left = lhs.0.weight + min(Double(lhs.1 - 1) * 0.01, 0.02)
                let right = rhs.0.weight + min(Double(rhs.1 - 1) * 0.01, 0.02)
                return left < right
            }

        let isKnownATS = atsDomains.contains { normalized.contains($0) }
        var confidence = matched.map { min($0.0.weight + Double($0.1 - 1) * 0.01, 0.99) } ?? 0
        if matched != nil, isKnownATS { confidence = min(confidence + 0.01, 0.99) }

        let company = extractCompany(subject: message.subject, sender: message.sender)
        let position = extractPosition(subject: message.subject)
        let externalID = extractExternalJobID(from: normalized, links: message.links)
        let dueAt = extractDate(from: message.bodyText)
        let summary = makeSummary(subject: message.subject, body: message.bodyText)

        return MailClassification(
            eventType: matched?.0.type,
            confidence: confidence,
            company: company,
            position: position,
            externalJobID: externalID,
            dueAt: dueAt,
            summary: summary
        )
    }

    static func makeCandidate(
        message: MailMessageEnvelope,
        connection: MailConnection,
        jobs: [Job]
    ) -> PendingMailCandidate? {
        let classification = classify(message)
        guard classification.eventType != nil || classification.confidence >= 0.45 else { return nil }
        let immutableID = stableMessageID(message, provider: connection.provider)
        let hash = SourceMessageHasher.hash(
            provider: connection.provider,
            stableAccountID: connection.providerAccountStableID,
            immutableMessageID: immutableID
        )
        let threadHash = message.threadID.map {
            SourceMessageHasher.scopedHash(provider: connection.provider, stableAccountID: connection.providerAccountStableID, kind: "thread", value: $0)
        }
        let exclusionKeys = exclusionRuleKeys(message: message, connection: connection)
        let match = ApplicationMailMatcher.bestMatch(classification: classification, message: message, sourceThreadHash: threadHash, jobs: jobs)
        return PendingMailCandidate(
            mailConnectionID: connection.id,
            sourceLineageID: connection.sourceLineageID,
            provider: connection.provider,
            immutableMessageID: immutableID,
            sourceMessageHash: hash,
            sourceThreadHash: threadHash,
            exclusionRuleKeys: exclusionKeys,
            receivedAt: message.receivedAt,
            senderDisplay: redactedSender(message.sender),
            subjectDisplay: String(message.subject.prefix(180)),
            summary: classification.summary,
            suggestedEventType: classification.eventType,
            suggestedApplicationID: match.jobID,
            suggestedCompany: classification.company,
            suggestedPosition: classification.position,
            suggestedOccurredAt: message.receivedAt,
            suggestedDueAt: classification.dueAt,
            classificationConfidence: classification.confidence,
            matchConfidence: match.confidence
        )
    }

    static func exclusionRuleKeys(message: MailMessageEnvelope, connection: MailConnection) -> [String] {
        let normalizedSender = senderIdentity(message.sender)
        let normalizedTemplate = normalize(message.subject)
            .replacingOccurrences(of: #"\b\d+\b"#, with: "#", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return [
            SourceMessageHasher.scopedHash(provider: connection.provider, stableAccountID: connection.providerAccountStableID, kind: "sender", value: normalizedSender),
            SourceMessageHasher.scopedHash(provider: connection.provider, stableAccountID: connection.providerAccountStableID, kind: "template", value: "\(normalizedSender)|\(normalizedTemplate)")
        ]
    }

    private static func stableMessageID(_ message: MailMessageEnvelope, provider: MailProvider) -> String {
        if [.qq, .netease163].contains(provider),
           let id = message.internetMessageID?.trimmingCharacters(in: .whitespacesAndNewlines),
           id.hasPrefix("<"), id.hasSuffix(">"), id.contains("@") {
            return id
        }
        return message.immutableMessageID
    }

    private static func extractExternalJobID(from text: String, links: [URL]) -> String? {
        let patterns = [
            #"(?:requisition|req|job|position)[\s_#:-]*(?:id|number|no\.?)[\s_#:-]*([a-z0-9-]{4,32})"#,
            #"(?:gh_jid|jobid|job_id|requisitionid)=([a-z0-9-]{4,64})"#
        ]
        let searchable = text + " " + links.map(\.absoluteString).joined(separator: " ")
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
                  let match = regex.firstMatch(in: searchable, range: NSRange(searchable.startIndex..., in: searchable)),
                  match.numberOfRanges > 1,
                  let range = Range(match.range(at: 1), in: searchable) else { continue }
            return String(searchable[range]).lowercased()
        }
        return nil
    }

    private static func extractCompany(subject: String, sender: String) -> String? {
        let subjectPatterns = [
            #"(?:at|with|from)\s+([\p{L}0-9][\p{L}0-9 .&'-]{1,50})(?:$|[-:|])"#,
            #"([\p{Han}A-Za-z0-9][\p{Han}A-Za-z0-9·.&'-]{1,30})(?:招聘|校园招聘|人才招聘)"#
        ]
        for pattern in subjectPatterns {
            if let value = firstCapture(pattern: pattern, in: subject) { return cleanEntity(value) }
        }
        guard let domain = sender.split(separator: "@").last.map(String.init)?.lowercased() else { return nil }
        let excluded = ["gmail.com", "outlook.com", "hotmail.com", "qq.com", "163.com"] + atsDomains
        guard !excluded.contains(where: { domain == $0 || domain.hasSuffix("." + $0) }) else { return nil }
        return domain.split(separator: ".").dropLast().last.map { String($0).capitalized }
    }

    private static func extractPosition(subject: String) -> String? {
        let patterns = [
            #"(?:application|interview|offer)\s+(?:for|:)?\s*([^|–—:-]{2,80})"#,
            #"(?:申请|应聘|面试|录用)[：:\s]*([^|｜–—，,]{2,40})"#
        ]
        for pattern in patterns {
            if let value = firstCapture(pattern: pattern, in: subject) { return cleanEntity(value) }
        }
        return nil
    }

    private static func extractDate(from text: String) -> Date? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        return detector.matches(in: text, range: range).compactMap(\.date).first { $0 > Date().addingTimeInterval(-86_400) }
    }

    private static func makeSummary(subject: String, body: String) -> String? {
        let trimmedSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedSubject.isEmpty { return String(trimmedSubject.prefix(180)) }
        let collapsed = body.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return collapsed.isEmpty ? nil : String(collapsed.prefix(180))
    }

    private static func redactedSender(_ sender: String) -> String {
        let identity = senderIdentity(sender)
        guard let at = identity.lastIndex(of: "@") else { return String(identity.prefix(80)) }
        let local = identity[..<at]
        let domain = identity[identity.index(after: at)...]
        return "\(local.prefix(2))***@\(domain)"
    }

    private static func senderIdentity(_ sender: String) -> String {
        let pattern = #"([A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,})"#
        return firstCapture(pattern: pattern, in: sender)?.lowercased()
            ?? normalize(sender).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func firstCapture(pattern: String, in value: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)),
              match.numberOfRanges > 1,
              let range = Range(match.range(at: 1), in: value) else { return nil }
        return String(value[range])
    }

    private static func cleanEntity(_ value: String) -> String? {
        let cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        return cleaned.count >= 2 ? String(cleaned.prefix(80)) : nil
    }

    fileprivate static func normalize(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .lowercased()
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
    }
}

enum ApplicationMailMatcher {
    struct Result: Equatable {
        var jobID: UUID?
        var confidence: Double
    }

    static func bestMatch(classification: MailClassification, message: MailMessageEnvelope, sourceThreadHash: String? = nil, jobs: [Job]) -> Result {
        let scored = jobs.map { job -> (UUID, Double) in
            var score = 0.0
            if let sourceThreadHash,
               job.applicationEvents.contains(where: { $0.sourceThreadHash == sourceThreadHash }) {
                score = 0.995
            }
            if let externalID = classification.externalJobID,
               job.externalJobID?.caseInsensitiveCompare(externalID) == .orderedSame {
                score = 1.0
            }
            if score < 1,
               let source = job.sourceURL.flatMap(URL.init(string:)),
               message.links.contains(where: { linksMatch(source, $0) }) {
                score = max(score, 0.98)
            }
            let companySimilarity = tokenSimilarity(classification.company, job.companyName)
            let positionSimilarity = tokenSimilarity(classification.position, job.position)
            if companySimilarity >= 0.8, positionSimilarity >= 0.7 {
                score = max(score, 0.82 + min(positionSimilarity, companySimilarity) * 0.15)
            } else if companySimilarity >= 0.9 {
                // Company-only matches are intentionally low confidence.
                score = max(score, 0.45)
            }
            return (job.id, score)
        }.sorted { $0.1 > $1.1 }

        guard let best = scored.first, best.1 > 0 else { return Result(jobID: nil, confidence: 0) }
        if scored.count > 1, best.1 < 0.95, abs(best.1 - scored[1].1) < 0.08 {
            return Result(jobID: nil, confidence: best.1 * 0.7)
        }
        return Result(jobID: best.0, confidence: best.1)
    }

    private static func linksMatch(_ lhs: URL, _ rhs: URL) -> Bool {
        let leftHost = lhs.host?.lowercased().replacingOccurrences(of: "www.", with: "")
        let rightHost = rhs.host?.lowercased().replacingOccurrences(of: "www.", with: "")
        guard leftHost == rightHost else { return false }
        return lhs.path == rhs.path || (!lhs.lastPathComponent.isEmpty && lhs.lastPathComponent == rhs.lastPathComponent)
    }

    private static func tokenSimilarity(_ lhs: String?, _ rhs: String?) -> Double {
        guard let lhs, let rhs else { return 0 }
        let left = Set(tokens(lhs))
        let right = Set(tokens(rhs))
        guard !left.isEmpty, !right.isEmpty else { return 0 }
        return Double(left.intersection(right).count) / Double(left.union(right).count)
    }

    private static func tokens(_ value: String) -> [String] {
        MailRuleEngine.normalize(value)
            .components(separatedBy: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "\u{4e00}-\u{9fff}")).inverted)
            .filter { !$0.isEmpty }
    }
}
