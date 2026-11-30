import Foundation
import CryptoKit

enum MailProvider: String, Codable, CaseIterable, Identifiable {
    case gmail
    case microsoft
    case qq
    case netease163
    case local

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .local: return "mail.local.source".localized
        case .gmail: return "Gmail"
        case .microsoft: return "Outlook / Microsoft 365"
        case .qq: return "QQ 邮箱"
        case .netease163: return "163 邮箱"
        }
    }

    var isOAuth: Bool { self == .gmail || self == .microsoft }
}

enum MailCredentialKind: String, Codable {
    case oauth
    case imapAuthorizationCode
}

enum MailSyncResult: String, Codable {
    case idle
    case syncing
    case success
    case pausedForPaywall
    case needsReauth
    case failed
}

struct OAuthCursor: Codable, Equatable {
    var historyID: String?
    var lastFullScanAt: Date?
    var rebuildLookbackDays: Int = 90
}

struct OutlookFolderCursor: Codable, Equatable, Identifiable {
    var id: String { folderStableID }
    var folderStableID: String
    var wellKnownName: String
    var deltaLink: String?
    var lastRebuildAt: Date?
}

struct IMAPFolderCursor: Codable, Equatable, Identifiable {
    var id: String { normalizedFolder }
    var normalizedFolder: String
    var uidValidity: UInt64
    var lastSeenUID: UInt64
    var highestModSequence: UInt64?
    var lastRebuildAt: Date?
}

struct MailConnection: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var provider: MailProvider
    var displayEmail: String
    var providerAccountStableID: String
    var sourceLineageID: UUID = UUID()
    var credentialKind: MailCredentialKind
    var keychainCredentialReference: String
    var initialLookbackDays: Int = 90
    var lastSyncAt: Date?
    var lastSyncResult: MailSyncResult = .idle
    var lastErrorCode: MailConnectionErrorCode?
    var ruleVersion: String = MailRuleEngine.ruleVersion
    var isPaused: Bool = false
    var hasConsumedFreePreview: Bool = false
    var mailboxSnapshotVersion: Int?
    var gmailCursor: OAuthCursor?
    var outlookFolderCursors: [OutlookFolderCursor] = []
    var imapFolderCursors: [IMAPFolderCursor] = []

    var normalizedLookbackDays: Int {
        [30, 90, 180].contains(initialLookbackDays) ? initialLookbackDays : 90
    }
}

enum MailConnectionErrorCode: String, Codable, LocalizedError {
    case configurationMissing
    case authorizationDeclined
    case invalidCallback
    case tokenVerificationFailed
    case organizationPolicyBlocked
    case needsReauthorization
    case imapNotEnabled
    case invalidAuthorizationCode
    case providerRateLimited
    case tlsTrustFailed
    case networkUnavailable
    case cursorExpired
    case serverUnavailable
    case unknown

    var errorDescription: String? { localizedDescription }

    var localizedDescription: String {
        switch self {
        case .configurationMissing: return "该服务商尚未完成发布配置。"
        case .authorizationDeclined: return "你取消了邮箱授权，现有求职数据未受影响。"
        case .invalidCallback: return "授权回调校验失败，请重新连接。"
        case .tokenVerificationFailed: return "无法验证账号身份，请重新连接。"
        case .organizationPolicyBlocked: return "组织策略阻止连接，请联系管理员或改用其他邮箱。"
        case .needsReauthorization: return "邮箱授权已失效，请重新授权。"
        case .imapNotEnabled: return "邮箱尚未开启 IMAP，请按服务商指引开启后重试。"
        case .invalidAuthorizationCode: return "客户端授权码无效，请重新生成。"
        case .providerRateLimited: return "邮箱服务商暂时限制访问，请稍后重试。"
        case .tlsTrustFailed: return "无法建立可信的加密连接，未发送任何凭据。"
        case .networkUnavailable: return "网络不可用，本地记录仍可正常使用。"
        case .cursorExpired: return "同步位置已过期，将安全重建最近邮件索引。"
        case .serverUnavailable: return "邮箱服务暂时不可用，请稍后重试。"
        case .unknown: return "同步失败，现有求职数据未受影响。"
        }
    }
}

enum PendingMailCandidateState: String, Codable {
    case pending
    case ignored
    case notJobMail
}

struct PendingMailCandidate: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var mailConnectionID: UUID
    var sourceLineageID: UUID
    var provider: MailProvider
    var immutableMessageID: String
    var sourceMessageHash: String
    var receivedAt: Date
    var senderDisplay: String?
    var subjectDisplay: String?
    var summary: String?
    var suggestedEventType: ApplicationEventType?
    var suggestedApplicationID: UUID?
    var suggestedCompany: String?
    var suggestedPosition: String?
    var suggestedOccurredAt: Date?
    var suggestedDueAt: Date?
    var classificationConfidence: Double?
    var matchConfidence: Double?
    var state: PendingMailCandidateState = .pending
    var ruleVersion: String = MailRuleEngine.ruleVersion
    var createdAt: Date = Date()
    var expiresAt: Date = Calendar.current.date(byAdding: .day, value: 30, to: Date()) ?? Date()

    var isHighRisk: Bool {
        suggestedEventType == .offer || suggestedEventType == .rejected || suggestedEventType == .withdrawn
    }
}

/// Message content retained in the protected local browsing cache.
struct MailMessageEnvelope: Equatable, Codable {
    var immutableMessageID: String
    var internetMessageID: String?
    var threadID: String?
    var sender: String
    var subject: String
    var receivedAt: Date
    var bodyText: String
    var bodyHTML: String?
    var links: [URL]
    var folder: String?
    var providerMetadata: [String: String] = [:]
}

struct MailClassification: Equatable {
    var eventType: ApplicationEventType?
    var confidence: Double
    var company: String?
    var position: String?
    var externalJobID: String?
    var dueAt: Date?
    var summary: String?
}

struct ProviderConfig: Codable, Equatable {
    var provider: MailProvider
    var configVersion: String
    var authType: MailCredentialKind
    var imapHost: String?
    var imapPort: UInt16?
    var requiresTLS: Bool
    var allowedEmailDomains: [String]
    var inboxFolderAliases: [String]
    var junkFolderAliases: [String]
    var supportedCapabilities: [String]
    var authorizationHelpURL: URL?
    var accountSecurityURL: URL?

    static let bundled: [MailProvider: ProviderConfig] = [
        .gmail: ProviderConfig(provider: .gmail, configVersion: "2026.09", authType: .oauth, requiresTLS: true, allowedEmailDomains: [], inboxFolderAliases: ["INBOX"], junkFolderAliases: ["SPAM"], supportedCapabilities: ["history"], authorizationHelpURL: nil, accountSecurityURL: URL(string: "https://myaccount.google.com/permissions")),
        .microsoft: ProviderConfig(provider: .microsoft, configVersion: "2026.09", authType: .oauth, requiresTLS: true, allowedEmailDomains: [], inboxFolderAliases: ["inbox"], junkFolderAliases: ["junkemail"], supportedCapabilities: ["delta", "immutable-id"], authorizationHelpURL: nil, accountSecurityURL: URL(string: "https://account.live.com/consent/Manage")),
        .qq: ProviderConfig(provider: .qq, configVersion: "2026.09", authType: .imapAuthorizationCode, imapHost: "imap.qq.com", imapPort: 993, requiresTLS: true, allowedEmailDomains: ["qq.com"], inboxFolderAliases: ["INBOX"], junkFolderAliases: ["Junk", "Spam", "垃圾邮件"], supportedCapabilities: ["UID", "CONDSTORE"], authorizationHelpURL: URL(string: "https://help.mail.qq.com/detail/106/985"), accountSecurityURL: URL(string: "https://mail.qq.com")),
        .netease163: ProviderConfig(provider: .netease163, configVersion: "2026.09", authType: .imapAuthorizationCode, imapHost: "imap.163.com", imapPort: 993, requiresTLS: true, allowedEmailDomains: ["163.com"], inboxFolderAliases: ["INBOX"], junkFolderAliases: ["Junk", "Spam", "垃圾邮件"], supportedCapabilities: ["UID", "CONDSTORE"], authorizationHelpURL: URL(string: "https://help.mail.163.com"), accountSecurityURL: URL(string: "https://mail.163.com"))
    ]

    func accepts(email: String) -> Bool {
        guard !allowedEmailDomains.isEmpty else { return true }
        let parts = email.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty,
              !email.contains(where: { $0.isNewline || $0 == "\0" }) else { return false }
        let domain = String(parts[1]).lowercased()
        return allowedEmailDomains.contains(domain)
    }
}

enum SourceMessageHasher {
    static func hash(provider: MailProvider, stableAccountID: String, immutableMessageID: String) -> String {
        var bytes = Data([0x01])
        [provider.rawValue, stableAccountID, immutableMessageID].forEach { component in
            let data = Data(component.utf8)
            var length = UInt32(data.count).bigEndian
            withUnsafeBytes(of: &length) { bytes.append(contentsOf: $0) }
            bytes.append(data)
        }
        return SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }
}


// A local, file-protected snapshot for read-only message browsing.
struct BrowsableMailMessage: Identifiable, Codable, Equatable {
    var connectionID: UUID
    var message: MailMessageEnvelope

    var id: String { connectionID.uuidString + ":" + message.immutableMessageID }
}

/// A single atomic file keeps pasted content and its pending decision consistent.
struct LocalMailImport: Codable {
    var message: BrowsableMailMessage
    var candidate: PendingMailCandidate?
}

enum LocalMailImportError: LocalizedError {
    case required, tooLarge, duplicate
    var errorDescription: String? {
        switch self {
        case .required: return "mail.local.required".localized
        case .tooLarge: return "mail.local.too.large".localized
        case .duplicate: return "mail.local.duplicate".localized
        }
    }
}
