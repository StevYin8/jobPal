import Foundation
import Combine
import CryptoKit

@MainActor
final class MailTrackingManager: ObservableObject {
    static let shared = MailTrackingManager()

    @Published private(set) var connections: [MailConnection] = []
    @Published private(set) var candidates: [PendingMailCandidate] = []
    @Published private(set) var messages: [BrowsableMailMessage] = []
    @Published private(set) var isSyncing = false
    @Published var lastError: MailConnectionErrorCode?

    private var syncingConnectionIDs = Set<UUID>()
    private var isConnecting = false
    private var localImports: [LocalMailImport] = []
    private var localImportsReadable = true
    private var remoteStateReadable = true
    private static let localConnectionID = UUID(uuidString: "79BD1306-6213-45F4-B43A-01E866097424")!
    private let store: ProtectedMailStore
    private let credentialStore = SecureCredentialStore.shared

    init(store: ProtectedMailStore = .shared) {
        self.store = store
        do {
            connections = try store.loadConnections()
            candidates = try store.loadCandidates()
        } catch {
            connections = []
            candidates = []
            remoteStateReadable = false
            lastError = .unknown
        }
        do {
            messages = try store.loadMessages().filter { item in
                connections.contains { $0.id == item.connectionID }
            }
        } catch {
            // A damaged message cache must not hide connected accounts.
            for index in connections.indices { connections[index].mailboxSnapshotVersion = nil }
            lastError = .unknown
        }
        do {
            localImports = try store.loadLocalImports()
            messages += localImports.map(\.message)
            messages.sort { $0.message.receivedAt > $1.message.receivedAt }
            candidates += localImports.compactMap(\.candidate).filter { $0.expiresAt > Date() }
        } catch {
            // Preserve an unreadable original rather than overwriting it on the next import.
            localImportsReadable = false
            lastError = .unknown
        }
    }

    var pendingCandidates: [PendingMailCandidate] {
        candidates.filter { $0.state == .pending }.sorted { $0.receivedAt > $1.receivedAt }
    }

    var maximumConnections: Int {
        TrackerFeatureFlags.releaseCAdvancedOrganization ? 3 : 1
    }

    func connectOAuth(provider: MailProvider) async throws {
        guard !isConnecting else { throw MailConnectionErrorCode.providerRateLimited }
        isConnecting = true
        defer { isConnecting = false }
        try validateCanConnect(provider: provider)
        let connection = try await MailOAuthService.shared.connect(provider: provider)
        connections.append(connection)
        do {
            try persist()
        } catch {
            connections.removeAll { $0.id == connection.id }
            try? credentialStore.delete(reference: connection.keychainCredentialReference)
            throw error
        }
    }

    func connectIMAP(provider: MailProvider, email: String, authorizationCode: String, confirmedDedicatedCode: Bool) async throws {
        guard !isConnecting else { throw MailConnectionErrorCode.providerRateLimited }
        isConnecting = true
        defer { isConnecting = false }
        try validateCanConnect(provider: provider)
        guard confirmedDedicatedCode else { throw MailConnectionErrorCode.invalidAuthorizationCode }
        guard let config = ProviderConfig.bundled[provider], config.authType == .imapAuthorizationCode,
              config.accepts(email: email), !authorizationCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw MailConnectionErrorCode.invalidAuthorizationCode
        }
        let normalizedEmail = email.precomposedStringWithCompatibilityMapping.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let reference = "mail.imap.\(UUID().uuidString)"
        try credentialStore.save(IMAPCredential(email: normalizedEmail, authorizationCode: authorizationCode.trimmingCharacters(in: .whitespacesAndNewlines)), reference: reference)
        let connection = MailConnection(
            provider: provider,
            displayEmail: normalizedEmail,
            providerAccountStableID: normalizedEmail,
            credentialKind: .imapAuthorizationCode,
            keychainCredentialReference: reference
        )
        do {
            // Credentials are kept only after a trusted TLS connection and read-only EXAMINE succeeds.
            try await MailProviderSync.validateIMAP(connection)
            var validated = connection
            validated.lastSyncResult = .idle
            connections.append(validated)
            try persist()
        } catch {
            connections.removeAll { $0.id == connection.id }
            try? credentialStore.delete(reference: reference)
            lastError = mapIMAPError(error)
            throw mapIMAPError(error)
        }
    }

    func syncAll(jobs: [Job]) async {
        guard TrackerFeatureFlags.emailConnections, !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }
        for connection in connections where !connection.isPaused {
            await sync(connectionID: connection.id, jobs: jobs)
        }
    }

    func sync(connectionID: UUID, jobs: [Job]) async {
        guard TrackerFeatureFlags.emailConnections, !syncingConnectionIDs.contains(connectionID),
              let index = connections.firstIndex(where: { $0.id == connectionID }), !connections[index].isPaused else { return }
        syncingConnectionIDs.insert(connectionID)
        defer { syncingConnectionIDs.remove(connectionID) }
        connections[index].lastSyncResult = .syncing
        connections[index].lastErrorCode = nil
        try? persist()
        do {
            var working = connections[index]
            // Older builds advanced cursors without retaining browsable messages.
            // Rebuild once, even when the old candidate list was empty.
            if working.mailboxSnapshotVersion != 3 {
                working.gmailCursor = nil
                working.outlookFolderCursors = working.outlookFolderCursors.map {
                    var cursor = $0
                    cursor.deltaLink = nil
                    return cursor
                }
                working.imapFolderCursors = []
            }
            let output = try await MailProviderSync.sync(working)
            guard let index = connections.firstIndex(where: { $0.id == connectionID }) else { return }
            var merged = Dictionary(messages.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
            for message in output.messages {
                let item = BrowsableMailMessage(connectionID: connectionID, message: message)
                merged[item.id] = item
            }
            let nextMessages = merged.values.sorted { $0.message.receivedAt > $1.message.receivedAt }
            // Persist the snapshot before committing a cursor so a retry cannot skip mail.
            try store.saveMessages(nextMessages)
            messages = nextMessages
            var newCandidates = output.messages.compactMap { message in
                MailRuleEngine.makeCandidate(message: message, connection: working, jobs: jobs)
            }
            let acceptedHashes = Set(jobs.flatMap(\.applicationEvents).compactMap(\.sourceMessageHash))
            let existingHashes = Set(candidates.map(\.sourceMessageHash)).union(acceptedHashes)
            newCandidates.removeAll { existingHashes.contains($0.sourceMessageHash) }
            newCandidates = deduplicated(newCandidates)
            candidates.append(contentsOf: newCandidates)

            let state = connections[index]
            var committed = output.connection
            committed.id = state.id
            committed.isPaused = state.isPaused
            committed.sourceLineageID = state.sourceLineageID
            committed.keychainCredentialReference = state.keychainCredentialReference
            committed.mailboxSnapshotVersion = 3
            committed.lastSyncAt = Date()
            committed.lastSyncResult = .success
            committed.lastErrorCode = nil
            connections[index] = committed
            lastError = nil
            try persist()
        } catch let error as MailConnectionErrorCode {
            guard let index = connections.firstIndex(where: { $0.id == connectionID }) else { return }
            connections[index].lastSyncResult = error == .needsReauthorization ? .needsReauth : .failed
            connections[index].lastErrorCode = error
            lastError = error
            try? persist()
        } catch {
            guard let index = connections.firstIndex(where: { $0.id == connectionID }) else { return }
            connections[index].lastSyncResult = .failed
            connections[index].lastErrorCode = .unknown
            lastError = .unknown
            try? persist()
        }
    }

    /// User initiated, offline, no clipboard read and no provider authorization.
    func importLocalMail(sender: String, subject: String, body: String, receivedAt: Date, jobs: [Job]) throws {
        guard localImportsReadable else { throw MailConnectionErrorCode.unknown }
        let sender = sender.trimmingCharacters(in: .whitespacesAndNewlines)
        let subject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sender.isEmpty, !subject.isEmpty, !body.isEmpty else { throw LocalMailImportError.required }
        guard sender.utf8.count <= 1_024, subject.utf8.count <= 4_096, body.utf8.count <= 1_048_576 else { throw LocalMailImportError.tooLarge }
        // Length-delimited identity, independent of the form's default receipt date.
        let identity = try JSONEncoder().encode([sender, subject, body])
        let messageID = SHA256.hash(data: identity).map { String(format: "%02x", $0) }.joined()
        guard !localImports.contains(where: { $0.message.message.immutableMessageID == messageID }) else { throw LocalMailImportError.duplicate }
        let message = MailMessageEnvelope(immutableMessageID: messageID, sender: sender, subject: subject,
            receivedAt: receivedAt, bodyText: body, links: [])
        let classification = MailRuleEngine.classify(message)
        let hash = SourceMessageHasher.hash(provider: .local, stableAccountID: "local", immutableMessageID: messageID)
        guard !jobs.contains(where: { $0.applicationEvents.contains(where: { $0.sourceMessageHash == hash }) }) else { throw LocalMailImportError.duplicate }
        let match = ApplicationMailMatcher.bestMatch(classification: classification, message: message, jobs: jobs)
        let candidate = PendingMailCandidate(mailConnectionID: Self.localConnectionID, sourceLineageID: Self.localConnectionID,
            provider: .local, immutableMessageID: messageID, sourceMessageHash: hash, receivedAt: receivedAt,
            senderDisplay: sender, subjectDisplay: subject, summary: classification.summary,
            suggestedEventType: classification.eventType ?? .note, suggestedApplicationID: match.jobID,
            suggestedCompany: classification.company, suggestedPosition: classification.position,
            suggestedOccurredAt: receivedAt, classificationConfidence: classification.confidence, matchConfidence: match.confidence)
        let item = BrowsableMailMessage(connectionID: Self.localConnectionID, message: message)
        let updated = localImports + [LocalMailImport(message: item, candidate: candidate)]
        try store.saveLocalImports(updated)
        localImports = updated
        messages.append(item)
        messages.sort { $0.message.receivedAt > $1.message.receivedAt }
        candidates.append(candidate)
    }

    func candidate(id: UUID) -> PendingMailCandidate? { candidates.first { $0.id == id } }

    func removeCandidate(id: UUID) {
        let previous = candidates
        let isLocal = candidates.first(where: { $0.id == id })?.provider == .local
        candidates.removeAll { $0.id == id }
        do { if isLocal { try persistLocalImports() } else { try persist() } }
        catch { candidates = previous; lastError = .unknown }
    }

    @discardableResult
    func ignoreCandidate(id: UUID, notJobMail: Bool) -> Bool {
        guard let index = candidates.firstIndex(where: { $0.id == id }), candidates[index].state == .pending else { return false }
        let previous = candidates[index]
        candidates[index].state = notJobMail ? .notJobMail : .ignored
        do {
            if previous.provider == .local { try persistLocalImports() } else { try persist() }
            return true
        }
        catch { candidates[index] = previous; lastError = .unknown; return false }
    }

    func clearCandidates(connectionID: UUID? = nil) {
        if let connectionID { candidates.removeAll { $0.mailConnectionID == connectionID } }
        else { candidates.removeAll() }
        try? persist()
    }

    func setPaused(_ paused: Bool, connectionID: UUID) {
        guard let index = connections.firstIndex(where: { $0.id == connectionID }) else { return }
        connections[index].isPaused = paused
        try? persist()
    }

    func setOutlookArchiveTracking(_ enabled: Bool, connectionID: UUID) {
        guard let index = connections.firstIndex(where: { $0.id == connectionID && $0.provider == .microsoft }) else { return }
        if enabled {
            if connections[index].outlookFolderCursors.isEmpty {
                connections[index].outlookFolderCursors = [
                    OutlookFolderCursor(folderStableID: "inbox", wellKnownName: "inbox"),
                    OutlookFolderCursor(folderStableID: "junkemail", wellKnownName: "junkemail")
                ]
            }
            if !connections[index].outlookFolderCursors.contains(where: { $0.wellKnownName == "archive" }) {
                connections[index].outlookFolderCursors.append(
                    OutlookFolderCursor(folderStableID: "archive", wellKnownName: "archive")
                )
            }
        } else {
            connections[index].outlookFolderCursors.removeAll { $0.wellKnownName == "archive" }
        }
        try? persist()
    }

    func disconnect(connectionID: UUID) async {
        guard let connection = connections.first(where: { $0.id == connectionID }) else { return }
        if connection.credentialKind == .oauth { await MailOAuthService.shared.revoke(connection) }
        do {
            try credentialStore.delete(reference: connection.keychainCredentialReference)
            connections.removeAll { $0.id == connectionID }
            candidates.removeAll { $0.mailConnectionID == connectionID }
            messages.removeAll { $0.connectionID == connectionID }
            try store.saveMessages(messages)
            try persist()
        } catch {
            lastError = .unknown
        }
    }

    private func validateCanConnect(provider: MailProvider) throws {
        guard remoteStateReadable else { throw MailConnectionErrorCode.unknown }
        guard TrackerFeatureFlags.isMailProviderEnabled(provider) else { throw MailConnectionErrorCode.configurationMissing }
        guard connections.count < maximumConnections else { throw MailConnectionErrorCode.providerRateLimited }
        guard !connections.contains(where: { $0.provider == provider && !TrackerFeatureFlags.releaseCAdvancedOrganization }) else {
            throw MailConnectionErrorCode.providerRateLimited
        }
    }

    private func persist() throws {
        guard remoteStateReadable else { throw MailConnectionErrorCode.unknown }
        try store.saveConnections(connections)
        try store.saveCandidates(candidates.filter { $0.provider != .local })
        try persistLocalImports()
    }

    private func persistLocalImports() throws {
        if localImportsReadable {
            let updated = localImports.map { item -> LocalMailImport in
                var item = item
                item.candidate = candidates.first { $0.provider == .local && $0.immutableMessageID == item.message.message.immutableMessageID }
                return item
            }
            try store.saveLocalImports(updated)
            localImports = updated
        }
    }

    private func deduplicated(_ values: [PendingMailCandidate]) -> [PendingMailCandidate] {
        var seen = Set<String>()
        return values.filter { seen.insert($0.sourceMessageHash).inserted }
    }

    private func mapIMAPError(_ error: Error) -> MailConnectionErrorCode {
        if let value = error as? MailConnectionErrorCode { return value }
        if let value = error as? IMAPReadOnlySession.SessionError {
            switch value {
            case .authenticationFailed: return .invalidAuthorizationCode
            case .folderMissing: return .imapNotEnabled
            default: return .serverUnavailable
            }
        }
        return .networkUnavailable
    }
}
