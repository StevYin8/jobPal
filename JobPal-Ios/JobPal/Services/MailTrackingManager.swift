import Foundation
import Combine

struct MailDisconnectOutcome: Equatable {
    var localDataRemoved: Bool
    var providerRevoked: Bool?
    var accountSecurityURL: URL?
}

@MainActor
final class MailTrackingManager: ObservableObject {
    static let shared = MailTrackingManager()

    @Published private(set) var connections: [MailConnection] = []
    @Published private(set) var candidates: [PendingMailCandidate] = []
    @Published private(set) var exclusionRules: [MailExclusionRule] = []
    @Published private(set) var isSyncing = false
    @Published var lastError: MailConnectionErrorCode?

    private let store = ProtectedMailStore.shared
    private let credentialStore = SecureCredentialStore.shared

    private init() {
        do {
            connections = try store.loadConnections()
            candidates = try store.loadCandidates()
            exclusionRules = try store.loadExclusionRules()
        } catch {
            connections = []
            candidates = []
            exclusionRules = []
            lastError = .unknown
        }
    }

    var pendingCandidates: [PendingMailCandidate] {
        candidates.filter { $0.state == .pending }.sorted { $0.receivedAt > $1.receivedAt }
    }

    func maximumConnections(isPro: Bool) -> Int {
        isPro && TrackerFeatureFlags.releaseCAdvancedOrganization ? 3 : 1
    }

    func connectOAuth(provider: MailProvider, isPro: Bool, lookbackDays: Int = 90) async throws {
        try validateCanConnect(provider: provider, isPro: isPro)
        var connection = try await MailOAuthService.shared.connect(provider: provider)
        connection.initialLookbackDays = isPro ? normalizedLookbackDays(lookbackDays) : 30
        connection.gmailCursor?.rebuildLookbackDays = connection.initialLookbackDays
        connections.append(connection)
        do {
            try persist()
        } catch {
            connections.removeAll { $0.id == connection.id }
            try? credentialStore.delete(reference: connection.keychainCredentialReference)
            throw error
        }
    }

    func connectIMAP(provider: MailProvider, email: String, authorizationCode: String, confirmedDedicatedCode: Bool, isPro: Bool, lookbackDays: Int = 90) async throws {
        try validateCanConnect(provider: provider, isPro: isPro)
        guard confirmedDedicatedCode else { throw MailConnectionErrorCode.invalidAuthorizationCode }
        guard let config = ProviderConfig.bundled[provider], config.authType == .imapAuthorizationCode,
              config.accepts(email: email), !authorizationCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw MailConnectionErrorCode.invalidAuthorizationCode
        }
        let normalizedEmail = email.precomposedStringWithCompatibilityMapping.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let reference = "mail.imap.\(UUID().uuidString)"
        try credentialStore.save(IMAPCredential(email: normalizedEmail, authorizationCode: authorizationCode), reference: reference)
        let connection = MailConnection(
            provider: provider,
            displayEmail: normalizedEmail,
            providerAccountStableID: normalizedEmail,
            credentialKind: .imapAuthorizationCode,
            keychainCredentialReference: reference,
            initialLookbackDays: isPro ? normalizedLookbackDays(lookbackDays) : 30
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
            throw mapIMAPError(error)
        }
    }

    func syncAll(jobs: [Job], isPro: Bool) async {
        guard !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }
        for connection in connections where !connection.isPaused {
            await sync(connectionID: connection.id, jobs: jobs, isPro: isPro)
        }
    }

    func sync(connectionID: UUID, jobs: [Job], isPro: Bool) async {
        guard let index = connections.firstIndex(where: { $0.id == connectionID }), !connections[index].isPaused else { return }
        if !isPro, connections[index].hasConsumedFreePreview {
            connections[index].lastSyncResult = .pausedForPaywall
            try? persist()
            return
        }
        connections[index].lastSyncResult = .syncing
        connections[index].lastErrorCode = nil
        try? persist()
        do {
            var working = connections[index]
            if !isPro {
                working.initialLookbackDays = 30
                working.gmailCursor = working.provider == .gmail ? OAuthCursor() : nil
                working.outlookFolderCursors = []
                working.imapFolderCursors = []
            }
            let output = try await MailProviderSync.sync(working)
            var newCandidates = output.messages.compactMap { message in
                MailRuleEngine.makeCandidate(message: message, connection: working, jobs: jobs)
            }
            newCandidates.removeAll { Self.isExcluded($0, by: exclusionRules) }
            let acceptedHashes = Set(jobs.flatMap(\.applicationEvents).compactMap(\.sourceMessageHash))
            let existingHashes = Set(candidates.map(\.sourceMessageHash)).union(acceptedHashes)
            newCandidates.removeAll { existingHashes.contains($0.sourceMessageHash) }
            newCandidates = deduplicated(newCandidates)
            if !isPro { newCandidates = Array(newCandidates.sorted { $0.receivedAt > $1.receivedAt }.prefix(10)) }
            candidates.append(contentsOf: newCandidates)

            if isPro {
                let state = connections[index]
                var committed = output.connection
                committed.id = state.id
                committed.sourceLineageID = state.sourceLineageID
                committed.keychainCredentialReference = state.keychainCredentialReference
                committed.lastSyncAt = Date()
                committed.lastSyncResult = .success
                committed.lastErrorCode = nil
                connections[index] = committed
            } else {
                connections[index].hasConsumedFreePreview = true
                connections[index].lastSyncAt = Date()
                connections[index].lastSyncResult = .pausedForPaywall
            }
            lastError = nil
            try persist()
        } catch let error as MailConnectionErrorCode {
            connections[index].lastSyncResult = error == .needsReauthorization ? .needsReauth : .failed
            connections[index].lastErrorCode = error
            lastError = error
            try? persist()
        } catch {
            connections[index].lastSyncResult = .failed
            connections[index].lastErrorCode = .unknown
            lastError = .unknown
            try? persist()
        }
    }

    func candidate(id: UUID) -> PendingMailCandidate? { candidates.first { $0.id == id } }

    func removeCandidate(id: UUID) {
        candidates.removeAll { $0.id == id }
        try? persist()
    }

    func ignoreCandidate(id: UUID, notJobMail: Bool) {
        guard let index = candidates.firstIndex(where: { $0.id == id }) else { return }
        if notJobMail {
            let candidate = candidates[index]
            exclusionRules = Self.addingExclusionRules(for: candidate, to: exclusionRules)
        }
        candidates[index].state = notJobMail ? .notJobMail : .ignored
        try? persist()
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

    func setLookbackDays(_ days: Int, connectionID: UUID) {
        guard let index = connections.firstIndex(where: { $0.id == connectionID }) else { return }
        let normalized = normalizedLookbackDays(days)
        connections[index].initialLookbackDays = normalized
        connections[index].gmailCursor?.rebuildLookbackDays = normalized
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

    func disconnect(connectionID: UUID) async -> MailDisconnectOutcome {
        guard let connection = connections.first(where: { $0.id == connectionID }) else {
            return MailDisconnectOutcome(localDataRemoved: true, providerRevoked: nil, accountSecurityURL: nil)
        }
        let oauthCredential = connection.credentialKind == .oauth
            ? try? credentialStore.load(OAuthCredential.self, reference: connection.keychainCredentialReference)
            : nil
        try? credentialStore.delete(reference: connection.keychainCredentialReference)
        connections.removeAll { $0.id == connectionID }
        candidates.removeAll { $0.mailConnectionID == connectionID }
        exclusionRules.removeAll { $0.sourceLineageID == connection.sourceLineageID }
        do {
            try persist()
            let revoked = connection.credentialKind == .oauth
                ? await MailOAuthService.shared.revoke(connection, credential: oauthCredential)
                : nil
            return MailDisconnectOutcome(
                localDataRemoved: true,
                providerRevoked: revoked,
                accountSecurityURL: ProviderConfig.bundled[connection.provider]?.accountSecurityURL
            )
        } catch {
            lastError = .unknown
            return MailDisconnectOutcome(
                localDataRemoved: false,
                providerRevoked: nil,
                accountSecurityURL: ProviderConfig.bundled[connection.provider]?.accountSecurityURL
            )
        }
    }

    private func validateCanConnect(provider: MailProvider, isPro: Bool) throws {
        guard TrackerFeatureFlags.isMailProviderEnabled(provider) else { throw MailConnectionErrorCode.configurationMissing }
        guard connections.count < maximumConnections(isPro: isPro) else { throw MailConnectionErrorCode.providerRateLimited }
        guard !connections.contains(where: { $0.provider == provider && !TrackerFeatureFlags.releaseCAdvancedOrganization }) else {
            throw MailConnectionErrorCode.providerRateLimited
        }
    }

    private func normalizedLookbackDays(_ value: Int) -> Int {
        [30, 90, 180].contains(value) ? value : 90
    }

    private func persist() throws {
        try store.saveConnections(connections)
        try store.saveCandidates(candidates)
        try store.saveExclusionRules(exclusionRules)
    }

    private func deduplicated(_ values: [PendingMailCandidate]) -> [PendingMailCandidate] {
        var seen = Set<String>()
        return values.filter { seen.insert($0.sourceMessageHash).inserted }
    }

    nonisolated static func isExcluded(_ candidate: PendingMailCandidate, by rules: [MailExclusionRule]) -> Bool {
        let blocked = Set(rules.lazy.filter { $0.sourceLineageID == candidate.sourceLineageID }.map(\.fingerprint))
        return !blocked.intersection(candidate.exclusionRuleKeys ?? []).isEmpty
    }

    nonisolated static func addingExclusionRules(for candidate: PendingMailCandidate, to rules: [MailExclusionRule]) -> [MailExclusionRule] {
        var output = rules
        var existing = Set(rules.map { "\($0.sourceLineageID.uuidString):\($0.fingerprint)" })
        for fingerprint in candidate.exclusionRuleKeys ?? [] {
            let key = "\(candidate.sourceLineageID.uuidString):\(fingerprint)"
            guard existing.insert(key).inserted else { continue }
            output.append(MailExclusionRule(sourceLineageID: candidate.sourceLineageID, fingerprint: fingerprint))
        }
        return output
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
