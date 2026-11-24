import Foundation
import Combine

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
    private let store: any MailTrackingStore
    @Published private(set) var candidateActionError: String?
    private let credentialStore = SecureCredentialStore.shared
    private let removeCredential: (String) throws -> Void
    @Published private var disconnectingIDs = Set<UUID>()
    enum StorageSection: Hashable { case connections, candidates, messages }
    @Published private(set) var unreadableSections = Set<StorageSection>()
    @Published private(set) var connectionActionError: String?
    var hasStorageReadFailure: Bool { !unreadableSections.isEmpty }

    init(store: any MailTrackingStore = ProtectedMailStore.shared,
         removeCredential: @escaping (String) throws -> Void = { try SecureCredentialStore.shared.delete(reference: $0) }) {
        self.store = store
        self.removeCredential = removeCredential
        reloadFromStorage()
    }

    /// Retain the last readable state and never overwrite a file that failed to load.
    @discardableResult
    func reloadFromStorage() -> Bool {
        var failed = Set<StorageSection>()
        do { connections = try store.loadConnections() } catch { failed.insert(.connections) }
        do { candidates = try store.loadCandidates() } catch { failed.insert(.candidates) }
        do {
            messages = try store.loadMessages().filter { item in
                failed.contains(.connections) || item.connectionID == LocalMailImport.sourceID
                    || connections.contains { $0.id == item.connectionID }
            }
        } catch { failed.insert(.messages) }
        unreadableSections = failed
        if failed.isEmpty {
            if lastError == .storageUnavailable { lastError = nil }
            connectionActionError = nil
        } else {
            lastError = .storageUnavailable
            connectionActionError = "mail.storage.read.failed".localized
        }
        return failed.isEmpty
    }

    func dismissConnectionActionError() { connectionActionError = nil }
    func isDisconnecting(_ id: UUID) -> Bool { disconnectingIDs.contains(id) }

    private func requireReadableStorage() throws {
        guard !hasStorageReadFailure else { throw MailConnectionErrorCode.storageUnavailable }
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
        guard !isSyncing, !hasStorageReadFailure else { return }
        isSyncing = true
        defer { isSyncing = false }
        for connection in connections where !connection.isPaused {
            await sync(connectionID: connection.id, jobs: jobs)
        }
    }

    func sync(connectionID: UUID, jobs: [Job]) async {
        guard !hasStorageReadFailure, !syncingConnectionIDs.contains(connectionID),
              let index = connections.firstIndex(where: { $0.id == connectionID }), !connections[index].isPaused, connections[index].lastSyncResult != .disconnecting else { return }
        syncingConnectionIDs.insert(connectionID)
        defer { syncingConnectionIDs.remove(connectionID) }
        connections[index].lastSyncResult = .syncing
        connections[index].lastErrorCode = nil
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
            try commitSyncOutput(output, connectionID: connectionID, jobs: jobs)
        } catch let error as MailConnectionErrorCode {
            guard let index = connections.firstIndex(where: { $0.id == connectionID }),
                  connections[index].lastSyncResult != .disconnecting else { return }
            connections[index].lastSyncResult = error == .needsReauthorization ? .needsReauth : .failed
            connections[index].lastErrorCode = error
            lastError = error
            try? persist()
        } catch {
            guard let index = connections.firstIndex(where: { $0.id == connectionID }),
                  connections[index].lastSyncResult != .disconnecting else { return }
            connections[index].lastSyncResult = .failed
            connections[index].lastErrorCode = .unknown
            lastError = .unknown
            try? persist()
        }
    }

    /// Commit durable messages and review items before advancing provider cursors.
    /// A partial write keeps the old cursor, so the next fetch can replay safely.
    func commitSyncOutput(_ output: MailSyncOutput, connectionID: UUID, jobs: [Job]) throws {
        try requireReadableStorage()
        guard let index = connections.firstIndex(where: { $0.id == connectionID }),
              connections[index].lastSyncResult != .disconnecting else { return }
        let state = connections[index]
        var merged = Dictionary(messages.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        for message in output.messages {
            let item = BrowsableMailMessage(connectionID: connectionID, message: message)
            merged[item.id] = item
        }
        let nextMessages = merged.values.sorted { $0.message.receivedAt > $1.message.receivedAt }
        try store.saveMessages(nextMessages)
        messages = nextMessages
        let existingHashes = Set(candidates.map(\.sourceMessageHash))
            .union(jobs.flatMap(\.applicationEvents).compactMap(\.sourceMessageHash))
        let added = deduplicated(output.messages.compactMap {
            MailRuleEngine.makeCandidate(message: $0, connection: state, jobs: jobs)
        }.filter { !existingHashes.contains($0.sourceMessageHash) })
        let nextCandidates = candidates + added
        try store.saveCandidates(nextCandidates)
        candidates = nextCandidates

        // Start from current user settings, which may have changed during fetch.
        var committed = state
        committed.gmailCursor = output.connection.gmailCursor
        committed.imapFolderCursors = output.connection.imapFolderCursors
        let tracksArchive = state.outlookFolderCursors.contains { $0.wellKnownName == "archive" }
        committed.outlookFolderCursors = output.connection.outlookFolderCursors.filter {
            $0.wellKnownName != "archive" || tracksArchive
        }
        for cursor in state.outlookFolderCursors where !committed.outlookFolderCursors.contains(where: { $0.wellKnownName == cursor.wellKnownName }) {
            committed.outlookFolderCursors.append(cursor)
        }
        committed.mailboxSnapshotVersion = 3
        committed.lastSyncAt = Date()
        committed.lastSyncResult = .success
        committed.lastErrorCode = nil
        var nextConnections = connections
        nextConnections[index] = committed
        try store.saveConnections(nextConnections)
        connections = nextConnections
        lastError = nil
    }

    /// Returns false only for an already retained/confirmed message. A failed
    /// candidate write can retry from the persisted message; no cursor is involved.
    @discardableResult
    func importLocalMessage(_ message: MailMessageEnvelope, jobs: [Job]) throws -> Bool {
        try requireReadableStorage()
        let item = BrowsableMailMessage(connectionID: LocalMailImport.sourceID, message: message)
        let pending = LocalMailImport.candidate(message, jobs: jobs)
        let exists = messages.contains { $0.id == item.id }
        let handled = candidates.contains { $0.sourceMessageHash == pending.sourceMessageHash }
            || jobs.contains { $0.applicationEvents.contains { $0.sourceMessageHash == pending.sourceMessageHash } }
        if !exists {
            let next = (messages + [item]).sorted { $0.message.receivedAt > $1.message.receivedAt }
            try store.saveMessages(next)
            messages = next
        }
        if !handled {
            let next = candidates + [pending]
            try store.saveCandidates(next)
            candidates = next
        }
        candidateActionError = nil
        return !exists || !handled
    }

    func removeLocalMessage(_ item: BrowsableMailMessage) throws {
        try requireReadableStorage()
        guard item.connectionID == LocalMailImport.sourceID else { return }
        let hash = LocalMailImport.candidate(item.message, jobs: []).sourceMessageHash
        // Remove the pending item first. If deleting the cached text fails, the
        // original stays visible and this action can safely be retried.
        let nextCandidates = candidates.filter { $0.sourceMessageHash != hash }
        try store.saveCandidates(nextCandidates)
        candidates = nextCandidates
        let next = messages.filter { $0.id != item.id }
        try store.saveMessages(next)
        messages = next
    }

    func candidate(id: UUID) -> PendingMailCandidate? { candidates.first { $0.id == id } }

    @discardableResult
    func removeCandidate(id: UUID) -> Bool {
        saveCandidateChange(candidates.filter { $0.id != id })
    }

    @discardableResult
    func ignoreCandidate(id: UUID, notJobMail: Bool) -> Bool {
        guard let index = candidates.firstIndex(where: { $0.id == id }) else { return false }
        var next = candidates
        next[index].state = notJobMail ? .notJobMail : .ignored
        return saveCandidateChange(next)
    }

    @discardableResult
    func clearCandidates(connectionID: UUID? = nil) -> Bool {
        saveCandidateChange(connectionID.map { id in candidates.filter { $0.mailConnectionID != id } } ?? [])
    }

    func dismissCandidateActionError() { candidateActionError = nil }
    func reportCandidateFailure(_ key: String = "mail.pending.save.failed") { candidateActionError = key.localized }

    private func saveCandidateChange(_ next: [PendingMailCandidate]) -> Bool {
        do {
            try requireReadableStorage()
            // Candidate-only actions must not partially save unrelated connections.
            try store.saveCandidates(next)
            candidates = next
            candidateActionError = nil
            return true
        } catch {
            reportCandidateFailure()
            return false
        }
    }

    @discardableResult
    func setPaused(_ paused: Bool, connectionID: UUID) -> Bool {
        guard let index = connections.firstIndex(where: { $0.id == connectionID }),
              connections[index].lastSyncResult != .disconnecting else { return false }
        var next = connections
        next[index].isPaused = paused
        return saveConnectionChange(next)
    }

    @discardableResult
    func setOutlookArchiveTracking(_ enabled: Bool, connectionID: UUID) -> Bool {
        guard let index = connections.firstIndex(where: { $0.id == connectionID && $0.provider == .microsoft }),
              connections[index].lastSyncResult != .disconnecting else { return false }
        var next = connections
        if enabled {
            if next[index].outlookFolderCursors.isEmpty {
                next[index].outlookFolderCursors = [
                    OutlookFolderCursor(folderStableID: "inbox", wellKnownName: "inbox"),
                    OutlookFolderCursor(folderStableID: "junkemail", wellKnownName: "junkemail")
                ]
            }
            if !next[index].outlookFolderCursors.contains(where: { $0.wellKnownName == "archive" }) {
                next[index].outlookFolderCursors.append(OutlookFolderCursor(folderStableID: "archive", wellKnownName: "archive"))
            }
        } else { next[index].outlookFolderCursors.removeAll { $0.wellKnownName == "archive" } }
        return saveConnectionChange(next)
    }

    private func saveConnectionChange(_ next: [MailConnection]) -> Bool {
        do {
            try requireReadableStorage()
            try store.saveConnections(next)
            connections = next
            connectionActionError = nil
            if lastError == .storageUnavailable { lastError = nil }
            return true
        } catch {
            connectionActionError = (hasStorageReadFailure ? "mail.storage.read.failed" : "mail.connections.save.failed").localized
            return false
        }
    }

    /// Persist a paused, retryable disconnect before touching credentials/cache.
    /// Partial cleanup keeps the connection visible in this state after restart.
    @discardableResult
    func disconnect(connectionID: UUID) async -> Bool {
        guard !disconnectingIDs.contains(connectionID),
              let index = connections.firstIndex(where: { $0.id == connectionID }) else { return false }
        var next = connections
        next[index].isPaused = true
        next[index].lastSyncResult = .disconnecting
        next[index].lastErrorCode = nil
        guard saveConnectionChange(next) else { return false }
        let connection = next[index]
        disconnectingIDs.insert(connectionID)
        defer { disconnectingIDs.remove(connectionID) }
        if connection.credentialKind == .oauth { await MailOAuthService.shared.revoke(connection) }
        do {
            try requireReadableStorage()
            try removeCredential(connection.keychainCredentialReference)
            let nextCandidates = candidates.filter { $0.mailConnectionID != connectionID }
            try store.saveCandidates(nextCandidates)
            candidates = nextCandidates
            let nextMessages = messages.filter { $0.connectionID != connectionID }
            try store.saveMessages(nextMessages)
            messages = nextMessages
            let nextConnections = connections.filter { $0.id != connectionID }
            try store.saveConnections(nextConnections)
            connections = nextConnections
            connectionActionError = nil
            if lastError == .storageUnavailable { lastError = nil }
            return true
        } catch {
            connectionActionError = "mail.connections.disconnect.incomplete".localized
            lastError = .storageUnavailable
            return false
        }
    }

    private func validateCanConnect(provider: MailProvider) throws {
        try requireReadableStorage()
        guard TrackerFeatureFlags.isMailProviderEnabled(provider) else { throw MailConnectionErrorCode.configurationMissing }
        guard connections.count < maximumConnections else { throw MailConnectionErrorCode.providerRateLimited }
        guard !connections.contains(where: { $0.provider == provider && !TrackerFeatureFlags.releaseCAdvancedOrganization }) else {
            throw MailConnectionErrorCode.providerRateLimited
        }
    }

    private func persist() throws {
        try requireReadableStorage()
        try store.saveConnections(connections)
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
