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

    init(store: any MailTrackingStore = ProtectedMailStore.shared) {
        self.store = store
        do {
            connections = try store.loadConnections()
            candidates = try store.loadCandidates()
        } catch {
            connections = []
            candidates = []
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
        guard !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }
        for connection in connections where !connection.isPaused {
            await sync(connectionID: connection.id, jobs: jobs)
        }
    }

    func sync(connectionID: UUID, jobs: [Job]) async {
        guard !syncingConnectionIDs.contains(connectionID),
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
        guard TrackerFeatureFlags.isMailProviderEnabled(provider) else { throw MailConnectionErrorCode.configurationMissing }
        guard connections.count < maximumConnections else { throw MailConnectionErrorCode.providerRateLimited }
        guard !connections.contains(where: { $0.provider == provider && !TrackerFeatureFlags.releaseCAdvancedOrganization }) else {
            throw MailConnectionErrorCode.providerRateLimited
        }
    }

    private func persist() throws {
        try store.saveConnections(connections)
        try store.saveCandidates(candidates)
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
