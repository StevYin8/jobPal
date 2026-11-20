import XCTest
@testable import JobPal

@MainActor
final class MailConnectionDurabilityTests: XCTestCase {
    private func message() throws -> MailMessageEnvelope {
        try LocalMailImport.parse(Data("From: Recruiter <qa@example.test>\nDate: Fri, 20 Nov 2026 09:30:00 +0800\nSubject: Interview invitation\nMessage-ID: <durability@example.test>\n\nPlease attend the interview.".utf8))
    }

    private func withStore(_ body: (ConnectionFaultStore, MailConnection) async throws -> Void) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("MailConnection-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = ConnectionFaultStore(root)
        let connection = MailConnection(provider: .qq, displayEmail: "qa@example.test",
            providerAccountStableID: "qa@example.test", credentialKind: .imapAuthorizationCode,
            keychainCredentialReference: "qa." + UUID().uuidString)
        let mail = try message()
        try store.saveConnections([connection])
        try store.saveMessages([BrowsableMailMessage(connectionID: connection.id, message: mail)])
        try store.saveCandidates([XCTUnwrap(MailRuleEngine.makeCandidate(message: mail, connection: connection, jobs: []))])
        store.connectionWrites = 0
        try await body(store, connection)
    }

    func testUnreadablePartPreservesReadableDataAndBlocksAllWritesUntilRetry() async throws {
        for part in ["connections", "candidates", "messages"] {
            try await withStore { store, connection in
                store.readFailure = part
                let manager = MailTrackingManager(store: store)
                XCTAssertTrue(manager.hasStorageReadFailure)
                if part != "connections" { XCTAssertEqual(manager.connections.count, 1) }
                if part != "candidates" { XCTAssertEqual(manager.candidates.count, 1) }
                if part != "messages" { XCTAssertEqual(manager.messages.count, 1) }
                XCTAssertFalse(manager.setPaused(true, connectionID: connection.id))
                XCTAssertFalse(manager.clearCandidates())
                XCTAssertThrowsError(try manager.importLocalMessage(message(), jobs: []))
                await manager.syncAll(jobs: [])
                XCTAssertEqual(store.connectionWrites, 0)
                XCTAssertEqual(try store.backing.loadConnections(), [connection])
                XCTAssertEqual(try store.backing.loadCandidates().count, 1)
                XCTAssertEqual(try store.backing.loadMessages().count, 1)
                store.readFailure = nil
                XCTAssertTrue(manager.reloadFromStorage())
                XCTAssertFalse(manager.hasStorageReadFailure)
                XCTAssertNil(manager.connectionActionError)
                XCTAssertTrue(manager.setPaused(true, connectionID: connection.id))
                XCTAssertTrue(try store.loadConnections()[0].isPaused)
            }
        }
    }

    func testPauseAndArchivePublishOnlyAfterDurableSaveAndSurviveReload() async throws {
        try await withStore { store, original in
            var connection = original
            connection.provider = .microsoft
            connection.credentialKind = .oauth
            try store.saveConnections([connection])
            let manager = MailTrackingManager(store: store)
            store.writeFailure = "connections"
            XCTAssertFalse(manager.setPaused(true, connectionID: connection.id))
            XCTAssertFalse(manager.setOutlookArchiveTracking(true, connectionID: connection.id))
            XCTAssertEqual(manager.connections, [connection])
            XCTAssertEqual(try store.loadConnections(), [connection])
            XCTAssertNotNil(manager.connectionActionError)
            manager.dismissConnectionActionError()
            XCTAssertNil(manager.connectionActionError)
            store.writeFailure = nil
            XCTAssertTrue(manager.setPaused(true, connectionID: connection.id))
            XCTAssertTrue(manager.setOutlookArchiveTracking(true, connectionID: connection.id))
            XCTAssertTrue(manager.setOutlookArchiveTracking(true, connectionID: connection.id))
            let reload = MailTrackingManager(store: store)
            XCTAssertTrue(reload.connections[0].isPaused)
            XCTAssertEqual(reload.connections[0].outlookFolderCursors.filter { $0.wellKnownName == "archive" }.count, 1)
            XCTAssertTrue(reload.setOutlookArchiveTracking(false, connectionID: connection.id))
            XCTAssertFalse(MailTrackingManager(store: store).connections[0].outlookFolderCursors.contains { $0.wellKnownName == "archive" })
        }
    }

    func testFailedDisconnectMarkerDoesNotTouchCredentialsOrCache() async throws {
        try await withStore { store, connection in
            var removed: [String] = []
            let manager = MailTrackingManager(store: store, removeCredential: { removed.append($0) })
            store.writeFailure = "connections"
            let result = await manager.disconnect(connectionID: connection.id)
            XCTAssertFalse(result)
            XCTAssertTrue(removed.isEmpty)
            XCTAssertEqual(manager.connections, [connection])
            XCTAssertEqual(try store.loadCandidates().count, 1)
            XCTAssertEqual(try store.loadMessages().count, 1)
            XCTAssertNotNil(manager.connectionActionError)
        }
    }

    func testCredentialFailureLeavesDurablePausedDisconnectThatCanRetryAfterRestart() async throws {
        try await withStore { store, connection in
            let manager = MailTrackingManager(store: store, removeCredential: { _ in throw CocoaError(.fileWriteNoPermission) })
            let result = await manager.disconnect(connectionID: connection.id)
            XCTAssertFalse(result)
            XCTAssertTrue(try store.loadConnections()[0].isPaused)
            XCTAssertEqual(try store.loadConnections()[0].lastSyncResult, .disconnecting)
            XCTAssertEqual(manager.messages.count, 1)
            XCTAssertEqual(manager.pendingCandidates.count, 1)
            let reload = MailTrackingManager(store: store, removeCredential: { _ in })
            XCTAssertFalse(reload.setPaused(false, connectionID: connection.id))
            await reload.sync(connectionID: connection.id, jobs: [])
            XCTAssertEqual(reload.connections[0].lastSyncResult, .disconnecting)
            let retried = await reload.disconnect(connectionID: connection.id)
            XCTAssertTrue(retried)
            XCTAssertTrue(MailTrackingManager(store: store).connections.isEmpty)
            XCTAssertTrue(try store.loadCandidates().isEmpty)
            XCTAssertTrue(try store.loadMessages().isEmpty)
        }
    }

    func testEachPartialCleanupFailureRemainsVisibleAndRetriesIdempotentlyAfterReload() async throws {
        for step in ["candidates", "messages", "finalConnection"] {
            try await withStore { store, connection in
                store.writeFailure = step == "finalConnection" ? nil : step
                store.failConnectionWriteNumber = step == "finalConnection" ? 2 : nil
                let manager = MailTrackingManager(store: store, removeCredential: { _ in })
                let result = await manager.disconnect(connectionID: connection.id)
                XCTAssertFalse(result)
                XCTAssertNotNil(manager.connectionActionError)
                XCTAssertEqual(manager.connections[0].lastSyncResult, .disconnecting)
                XCTAssertEqual(try store.loadConnections()[0].lastSyncResult, .disconnecting)
                XCTAssertTrue(try store.loadConnections()[0].isPaused)
                XCTAssertEqual(manager.candidates, try store.loadCandidates())
                XCTAssertEqual(manager.messages, try store.loadMessages())
                store.writeFailure = nil; store.failConnectionWriteNumber = nil
                let reload = MailTrackingManager(store: store, removeCredential: { _ in })
                let retried = await reload.disconnect(connectionID: connection.id)
                XCTAssertTrue(retried)
                XCTAssertTrue(try store.loadConnections().isEmpty)
                XCTAssertTrue(try store.loadCandidates().isEmpty)
                XCTAssertTrue(try store.loadMessages().isEmpty)
            }
        }
    }

    func testDisconnectPreservesOtherAccountsAndTheirCachedMail() async throws {
        try await withStore { store, connection in
            var other = connection; other.id = UUID(); other.providerAccountStableID = "other@example.test"
            other.sourceLineageID = UUID(); other.keychainCredentialReference = "qa." + UUID().uuidString
            let mail = try message()
            try store.saveConnections([connection, other])
            try store.saveMessages([BrowsableMailMessage(connectionID: connection.id, message: mail), BrowsableMailMessage(connectionID: other.id, message: mail)])
            let otherCandidate = try XCTUnwrap(MailRuleEngine.makeCandidate(message: mail, connection: other, jobs: []))
            try store.saveCandidates(store.loadCandidates() + [otherCandidate])
            var removed: [String] = []
            let manager = MailTrackingManager(store: store, removeCredential: { removed.append($0) })
            let result = await manager.disconnect(connectionID: connection.id)
            XCTAssertTrue(result)
            XCTAssertEqual(removed, [connection.keychainCredentialReference])
            XCTAssertEqual(try store.loadConnections(), [other])
            XCTAssertEqual(try store.loadCandidates(), [otherCandidate])
            XCTAssertEqual(try store.loadMessages().map(\.connectionID), [other.id])
        }
    }

    func testLateSyncOutputCannotResurrectDisconnectingAccountOrAdvanceItsCursor() async throws {
        try await withStore { store, original in
            var connection = original; connection.lastSyncResult = .disconnecting; connection.isPaused = true
            try store.saveConnections([connection]); store.connectionWrites = 0
            let manager = MailTrackingManager(store: store)
            var advanced = original; advanced.imapFolderCursors = [IMAPFolderCursor(normalizedFolder: "INBOX", uidValidity: 1, lastSeenUID: 99)]
            try manager.commitSyncOutput(MailSyncOutput(messages: [message()], connection: advanced), connectionID: original.id, jobs: [])
            XCTAssertEqual(manager.connections, [connection])
            XCTAssertEqual(store.connectionWrites, 0)
        }
    }

    func testFailedReloadKeepsLastKnownStateAndNeverTurnsItIntoAnEmptyAccountList() async throws {
        try await withStore { store, connection in
            let manager = MailTrackingManager(store: store)
            store.readFailure = "connections"
            XCTAssertFalse(manager.reloadFromStorage())
            XCTAssertEqual(manager.connections, [connection])
            XCTAssertEqual(manager.messages.count, 1)
            XCTAssertEqual(manager.pendingCandidates.count, 1)
            store.readFailure = nil
            XCTAssertTrue(manager.reloadFromStorage())
        }
    }

    func testUnreadableMailCannotCreateAJobBeforeCandidateCleanupFails() async throws {
        try await withStore { store, _ in
            let manager = MailTrackingManager(store: store)
            let id = try XCTUnwrap(manager.pendingCandidates.first).id
            store.readFailure = "candidates"
            XCTAssertFalse(manager.reloadFromStorage())
            let name = "MailReadFailure." + UUID().uuidString
            let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
            defer { defaults.removePersistentDomain(forName: name) }
            let data = DataManager(defaults: defaults, startServices: false, documentsDirectory: store.directory)
            XCTAssertFalse(data.acceptMailCandidate(id, company: "Blocked", position: "Role", mailManager: manager))
            XCTAssertTrue(data.jobs.isEmpty)
            XCTAssertEqual(try store.backing.loadCandidates().count, 1)
        }
    }
}

private final class ConnectionFaultStore: MailTrackingStore {
    let backing: ProtectedMailStore
    let directory: URL
    var readFailure: String?
    var writeFailure: String?
    var connectionWrites = 0
    var failConnectionWriteNumber: Int?
    init(_ root: URL) { directory = root; backing = ProtectedMailStore(directory: root) }
    func loadConnections() throws -> [MailConnection] {
        if readFailure == "connections" { throw CocoaError(.fileReadCorruptFile) }
        return try backing.loadConnections()
    }
    func saveConnections(_ values: [MailConnection]) throws {
        connectionWrites += 1
        if writeFailure == "connections" || connectionWrites == failConnectionWriteNumber { throw CocoaError(.fileWriteOutOfSpace) }
        try backing.saveConnections(values)
    }
    func loadCandidates() throws -> [PendingMailCandidate] {
        if readFailure == "candidates" { throw CocoaError(.fileReadCorruptFile) }
        return try backing.loadCandidates()
    }
    func saveCandidates(_ values: [PendingMailCandidate]) throws {
        if writeFailure == "candidates" { throw CocoaError(.fileWriteOutOfSpace) }
        try backing.saveCandidates(values)
    }
    func loadMessages() throws -> [BrowsableMailMessage] {
        if readFailure == "messages" { throw CocoaError(.fileReadCorruptFile) }
        return try backing.loadMessages()
    }
    func saveMessages(_ values: [BrowsableMailMessage]) throws {
        if writeFailure == "messages" { throw CocoaError(.fileWriteOutOfSpace) }
        try backing.saveMessages(values)
    }
}
