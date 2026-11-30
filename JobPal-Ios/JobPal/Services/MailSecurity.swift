import Foundation
import Security
import CryptoKit

struct OAuthCredential: Codable, Equatable {
    var accessToken: String
    var refreshToken: String?
    var idToken: String
    var tokenType: String
    var expiresAt: Date
    var scope: String
}

struct IMAPCredential: Codable, Equatable {
    var email: String
    var authorizationCode: String
}

enum SecureCredentialStoreError: Error {
    case encodeFailed
    case decodeFailed
    case keychain(OSStatus)
}

final class SecureCredentialStore {
    static let shared = SecureCredentialStore()
    private let service = "com.stev.dev.JobPal.mail"

    private init() {}

    func save<T: Encodable>(_ value: T, reference: String) throws {
        let data = try JSONEncoder().encode(value)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: reference
        ]
        let values: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let updateStatus = SecItemUpdate(query as CFDictionary, values as CFDictionary)
        if updateStatus == errSecSuccess { return }
        guard updateStatus == errSecItemNotFound else { throw SecureCredentialStoreError.keychain(updateStatus) }
        var insert = query
        values.forEach { insert[$0.key] = $0.value }
        let status = SecItemAdd(insert as CFDictionary, nil)
        guard status == errSecSuccess else { throw SecureCredentialStoreError.keychain(status) }
    }

    func load<T: Decodable>(_ type: T.Type, reference: String) throws -> T {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: reference,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess else { throw SecureCredentialStoreError.keychain(status) }
        guard let data = item as? Data else { throw SecureCredentialStoreError.decodeFailed }
        return try JSONDecoder().decode(type, from: data)
    }

    func delete(reference: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: reference
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw SecureCredentialStoreError.keychain(status)
        }
    }
}

enum PKCE {
    struct Values: Equatable {
        var verifier: String
        var challenge: String
        var state: String
        var nonce: String
    }

    static func make() -> Values {
        let verifier = randomURLSafeString(byteCount: 64)
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64URLEncodedString()
        return Values(
            verifier: verifier,
            challenge: challenge,
            state: randomURLSafeString(byteCount: 32),
            nonce: randomURLSafeString(byteCount: 32)
        )
    }

    private static func randomURLSafeString(byteCount: Int) -> String {
        var bytes = [UInt8](repeating: 0, count: byteCount)
        let status = SecRandomCopyBytes(kSecRandomDefault, byteCount, &bytes)
        precondition(status == errSecSuccess)
        return Data(bytes).base64URLEncodedString()
    }
}

extension Data {
    func base64URLEncodedString() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    init?(base64URL: String) {
        var value = base64URL.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        value += String(repeating: "=", count: (4 - value.count % 4) % 4)
        self.init(base64Encoded: value)
    }
}

enum ProtectedMailStoreError: Error {
    case applicationSupportUnavailable
}

final class ProtectedMailStore {
    static let shared = ProtectedMailStore()
    private let fileManager = FileManager.default
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private let storageDirectory: URL?

    init(directory: URL? = nil) { storageDirectory = directory }

    func loadConnections() throws -> [MailConnection] {
        try read([MailConnection].self, fileName: "connections.json") ?? []
    }

    func saveConnections(_ connections: [MailConnection]) throws {
        try write(connections, fileName: "connections.json")
    }

    func loadCandidates() throws -> [PendingMailCandidate] {
        let candidates = try read([PendingMailCandidate].self, fileName: "candidates.json") ?? []
        return candidates.filter { $0.expiresAt > Date() }
    }

    func saveCandidates(_ candidates: [PendingMailCandidate]) throws {
        try write(candidates.filter { $0.expiresAt > Date() }, fileName: "candidates.json")
    }

    func loadMessages() throws -> [BrowsableMailMessage] {
        try read([BrowsableMailMessage].self, fileName: "messages.json") ?? []
    }

    func saveMessages(_ messages: [BrowsableMailMessage]) throws {
        try write(messages, fileName: "messages.json")
    }

    func loadLocalImports() throws -> [LocalMailImport] {
        try read([LocalMailImport].self, fileName: "local-imports.json") ?? []
    }

    func saveLocalImports(_ imports: [LocalMailImport]) throws {
        try write(imports, fileName: "local-imports.json")
    }

    func clear(connectionID: UUID) throws {
        try saveCandidates(try loadCandidates().filter { $0.mailConnectionID != connectionID })
    }

    private func read<T: Decodable>(_ type: T.Type, fileName: String) throws -> T? {
        let url = try directory().appendingPathComponent(fileName)
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        return try decoder.decode(type, from: Data(contentsOf: url))
    }

    private func write<T: Encodable>(_ value: T, fileName: String) throws {
        let folder = try directory()
        let destination = folder.appendingPathComponent(fileName)
        let temporary = folder.appendingPathComponent(".\(UUID().uuidString).tmp")
        let data = try encoder.encode(value)
        try data.write(to: temporary, options: [.atomic, .completeFileProtection])
        if fileManager.fileExists(atPath: destination.path) {
            _ = try fileManager.replaceItemAt(destination, withItemAt: temporary)
        } else {
            try fileManager.moveItem(at: temporary, to: destination)
        }
        try fileManager.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: destination.path)
    }

    private func directory() throws -> URL {
        guard let base = storageDirectory ?? fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            throw ProtectedMailStoreError.applicationSupportUnavailable
        }
        let folder = storageDirectory == nil ? base.appendingPathComponent("JobPalMail", isDirectory: true) : base
        if !fileManager.fileExists(atPath: folder.path) {
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        }
        var protectedFolder = folder
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try protectedFolder.setResourceValues(values)
        return folder
    }
}
