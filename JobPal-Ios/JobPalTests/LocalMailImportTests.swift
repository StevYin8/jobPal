import XCTest
@testable import JobPal

@MainActor
final class LocalMailImportTests: XCTestCase {
    private func raw(id: String = "<interview-1@example.test>", body: String = "Your interview invitation.", extra: String = "") -> Data {
        Data(("From: Recruiter <recruiter@example.test>\nDate: Fri, 20 Nov 2026 09:30:00 +0800\nSubject: Interview invitation\nMessage-ID: \(id)\n\(extra)\n\(body)").utf8)
    }

    func testDecodesEncodedHeadersAndUsesActualDateWithoutRemoteHTML() throws {
        let input = raw(body: Data("你好，面试邀请".utf8).base64EncodedString(), extra: "Content-Type: text/plain; charset=utf-8\nContent-Transfer-Encoding: base64\n")
        let message = try LocalMailImport.parse(input)
        XCTAssertEqual(message.sender, "Recruiter <recruiter@example.test>")
        XCTAssertEqual(message.bodyText, "你好，面试邀请")
        XCTAssertEqual(message.receivedAt, ISO8601DateFormatter().date(from: "2026-11-20T01:30:00Z"))
        XCTAssertNil(message.bodyHTML)
        XCTAssertTrue(message.links.isEmpty)
        XCTAssertEqual(MailMIME.decodeHeader("=?UTF-8?B?6Z2i6K+V?= =?UTF-8?Q?_invitation?="), "面试 invitation")
    }

    func testMultipartUsesPlainAlternativeAndSkipsAttachments() throws {
        let body = """
        --mixed
        Content-Type: multipart/alternative; boundary="alt"

        --alt
        Content-Type: text/html; charset=utf-8

        <script>bad()</script><p>HTML fallback</p><img src="https://example.test/pixel">
        --alt
        Content-Type: text/plain; charset=utf-8
        Content-Transfer-Encoding: quoted-printable

        Real=20interview=20body
        --alt--
        --mixed
        Content-Disposition: attachment; filename="private.txt"
        Content-Type: text/plain

        SECRET ATTACHMENT
        --mixed--
        """
        let message = try LocalMailImport.parse(raw(body: body, extra: "Content-Type: multipart/mixed; boundary=mixed\n"))
        XCTAssertEqual(message.bodyText, "Real interview body")
        XCTAssertNil(message.bodyHTML)
    }

    func testHTMLOnlyImportProducesReadableTextAndNoActiveContent() throws {
        let message = try LocalMailImport.parse(raw(body: "<head><style>hidden</style></head><p>Interview &amp; offer</p><script>danger</script>", extra: "Content-Type: text/html; charset=utf-8\n"))
        XCTAssertEqual(message.bodyText, "Interview & offer")
        XCTAssertNil(message.bodyHTML)
    }

    func testLiteralUTF8SenderSubjectAndBodyRemainReadable() throws {
        let input = String(decoding: raw(body: "请准备项目案例。"), as: UTF8.self)
            .replacingOccurrences(of: "Recruiter <", with: "招聘同学 <")
            .replacingOccurrences(of: "Subject: Interview invitation", with: "Subject: 面试邀请 · iOS")
        let message = try LocalMailImport.parse(Data(input.utf8))
        XCTAssertEqual(message.sender, "招聘同学 <recruiter@example.test>")
        XCTAssertEqual(message.subject, "面试邀请 · iOS")
        XCTAssertEqual(message.bodyText, "请准备项目案例。")
    }

    func testIdentitySurvivesLineEndingAndBodyExportChangesButSeparatesSenders() throws {
        let first = try LocalMailImport.parse(raw())
        let crlf = String(decoding: raw(), as: UTF8.self).replacingOccurrences(of: "\n", with: "\r\n")
        XCTAssertEqual(first.immutableMessageID, try LocalMailImport.parse(Data(crlf.utf8)).immutableMessageID)
        XCTAssertEqual(first.immutableMessageID, try LocalMailImport.parse(raw(body: "Alternate export" )).immutableMessageID)
        let other = String(decoding: raw(), as: UTF8.self).replacingOccurrences(of: "recruiter@example.test", with: "different@example.test")
        XCTAssertNotEqual(first.immutableMessageID, try LocalMailImport.parse(Data(other.utf8)).immutableMessageID)
        let noID = try LocalMailImport.parse(raw(id: ""))
        XCTAssertNil(noID.internetMessageID)
        XCTAssertNotEqual(noID.immutableMessageID, try LocalMailImport.parse(raw(id: "", body: "Different")).immutableMessageID)
    }

    func testRejectsInvalidOrUndatedDataInsteadOfInventingTime() throws {
        for input in [Data(), Data([0]), Data("Subject: Not an email\n\nText".utf8)] {
            XCTAssertThrowsError(try LocalMailImport.parse(input))
        }
        for date in ["", "yesterday", "42 Nov 2026 25:30:00 +0800"] {
            let input = String(decoding: raw(), as: UTF8.self).replacingOccurrences(of: "Fri, 20 Nov 2026 09:30:00 +0800", with: date)
            XCTAssertThrowsError(try LocalMailImport.parse(Data(input.utf8))) { XCTAssertEqual($0 as? LocalMailImport.Failure, .missingDate) }
        }
        XCTAssertThrowsError(try LocalMailImport.parse(Data(repeating: 65, count: LocalMailImport.maximumBytes + 1))) {
            XCTAssertEqual($0 as? LocalMailImport.Failure, .tooLarge)
        }
    }

    func testReadsRealFileWithoutChangingItAndRejectsWrongFileType() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("interview.eml")
        let data = raw(); try data.write(to: url)
        XCTAssertEqual(try LocalMailImport.read(url).subject, "Interview invitation")
        XCTAssertEqual(try Data(contentsOf: url), data)
        XCTAssertThrowsError(try LocalMailImport.read(folder.appendingPathComponent("interview.pdf")))
        XCTAssertThrowsError(try LocalMailImport.read(folder.appendingPathComponent("missing.eml")))
    }

    private func withStore(_ body: (LocalImportFaultStore, URL, DataManager) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("LocalMail-" + UUID().uuidString)
        let name = "LocalMail." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { try? FileManager.default.removeItem(at: root); defaults.removePersistentDomain(forName: name) }
        let store = LocalImportFaultStore(root)
        try body(store, root, DataManager(defaults: defaults, startServices: false, documentsDirectory: root))
    }

    func testRealLocalImportRequiresReviewAndSurvivesRestartWithoutAccount() throws {
        try withStore { store, root, data in
            let message = try LocalMailImport.parse(raw())
            let manager = MailTrackingManager(store: store)
            XCTAssertTrue(try manager.importLocalMessage(message, jobs: data.jobs))
            XCTAssertTrue(manager.connections.isEmpty)
            XCTAssertTrue(data.jobs.isEmpty)
            let reloaded = MailTrackingManager(store: store)
            XCTAssertEqual(reloaded.messages.count, 1)
            let candidate = try XCTUnwrap(reloaded.pendingCandidates.first)
            XCTAssertEqual(candidate.provider, .localFile)
            XCTAssertEqual(candidate.receivedAt, message.receivedAt)
            XCTAssertFalse(try reloaded.importLocalMessage(message, jobs: data.jobs))
            XCTAssertTrue(data.acceptMailCandidate(candidate.id, company: "LocalMailQA", position: "iOS", mailManager: reloaded))
            XCTAssertEqual(data.jobs.count, 1)
            XCTAssertNil(data.jobs[0].applicationDate)
            let reloadJobs = DataManager(defaults: data.localDefaults, startServices: false, documentsDirectory: root)
            let reloadMail = MailTrackingManager(store: store)
            XCTAssertFalse(try reloadMail.importLocalMessage(message, jobs: reloadJobs.jobs))
            XCTAssertTrue(reloadMail.pendingCandidates.isEmpty)
            try reloadMail.removeLocalMessage(try XCTUnwrap(reloadMail.messages.first))
            XCTAssertTrue(MailTrackingManager(store: store).messages.isEmpty)
            XCTAssertEqual(reloadJobs.jobs[0].applicationEvents.count, 1, "Deleting local mail must retain confirmed job history")
        }
    }

    func testImportWriteFailuresPreserveReadableMailAndCanRetryAfterRestart() throws {
        try withStore { store, _, data in
            let message = try LocalMailImport.parse(raw())
            let manager = MailTrackingManager(store: store)
            store.failMessages = true
            XCTAssertThrowsError(try manager.importLocalMessage(message, jobs: data.jobs))
            XCTAssertTrue(manager.messages.isEmpty)
            XCTAssertTrue(manager.candidates.isEmpty)
            store.failMessages = false; store.failCandidates = true
            XCTAssertThrowsError(try manager.importLocalMessage(message, jobs: data.jobs))
            XCTAssertEqual(manager.messages.count, 1)
            XCTAssertTrue(manager.candidates.isEmpty)
            let reload = MailTrackingManager(store: store)
            XCTAssertEqual(reload.messages.count, 1)
            store.failCandidates = false
            XCTAssertTrue(try reload.importLocalMessage(message, jobs: data.jobs))
            XCTAssertEqual(reload.messages.count, 1)
            XCTAssertEqual(MailTrackingManager(store: store).pendingCandidates.count, 1)
        }
    }

    func testIgnoreAndNotJobReviewRemainHandledAfterRestart() throws {
        try withStore { store, _, data in
            let manager = MailTrackingManager(store: store)
            for notJob in [false, true] {
                let input = String(decoding: raw(id: "<review-\(notJob)@example.test>", body: "A personal note."), as: UTF8.self).replacingOccurrences(of: "Subject: Interview invitation", with: "Subject: Personal note")
                let message = try LocalMailImport.parse(Data(input.utf8))
                XCTAssertTrue(try manager.importLocalMessage(message, jobs: []))
                let candidate = try XCTUnwrap(manager.pendingCandidates.first)
                XCTAssertEqual(candidate.suggestedEventType, .note)
                XCTAssertTrue(manager.ignoreCandidate(id: candidate.id, notJobMail: notJob))
                let reload = MailTrackingManager(store: store)
                XCTAssertFalse(try reload.importLocalMessage(message, jobs: data.jobs))
                XCTAssertTrue(reload.pendingCandidates.isEmpty)
            }
        }
    }

    func testDeleteFailureKeepsRawMailVisibleAndRetryCompletes() throws {
        try withStore { store, _, _ in
            let manager = MailTrackingManager(store: store)
            try manager.importLocalMessage(LocalMailImport.parse(raw()), jobs: [])
            let item = try XCTUnwrap(manager.messages.first)
            store.failCandidates = true
            XCTAssertThrowsError(try manager.removeLocalMessage(item))
            XCTAssertEqual(manager.pendingCandidates.count, 1)
            store.failCandidates = false; store.failMessages = true
            XCTAssertThrowsError(try manager.removeLocalMessage(item))
            XCTAssertTrue(manager.pendingCandidates.isEmpty)
            XCTAssertEqual(manager.messages.count, 1)
            let reload = MailTrackingManager(store: store)
            XCTAssertEqual(reload.messages.count, 1)
            store.failMessages = false
            try reload.removeLocalMessage(item)
            XCTAssertTrue(MailTrackingManager(store: store).messages.isEmpty)
        }
    }

    func testSyncCursorNeverAdvancesAheadOfDurableMessagesAndCandidates() throws {
        for failure in ["messages", "candidates", "connections"] {
            try withStore { store, _, _ in
                var connection = MailConnection(provider: .gmail, displayEmail: "qa@example.test",
                    providerAccountStableID: "local-model-test", credentialKind: .oauth, keychainCredentialReference: "unused")
                connection.gmailCursor = OAuthCursor(historyID: "old")
                try store.saveConnections([connection])
                let manager = MailTrackingManager(store: store)
                var advanced = connection; advanced.gmailCursor = OAuthCursor(historyID: "new")
                let output = MailSyncOutput(messages: [try LocalMailImport.parse(raw())], connection: advanced)
                store.failMessages = failure == "messages"
                store.failCandidates = failure == "candidates"
                store.failConnections = failure == "connections"
                XCTAssertThrowsError(try manager.commitSyncOutput(output, connectionID: connection.id, jobs: []))
                XCTAssertEqual(manager.connections.first?.gmailCursor?.historyID, "old")
                XCTAssertEqual(try store.loadConnections().first?.gmailCursor?.historyID, "old")
                let reload = MailTrackingManager(store: store)
                store.failMessages = false; store.failCandidates = false; store.failConnections = false
                try reload.commitSyncOutput(output, connectionID: connection.id, jobs: [])
                let final = MailTrackingManager(store: store)
                XCTAssertEqual(final.connections.first?.gmailCursor?.historyID, "new")
                XCTAssertEqual(final.messages.count, 1)
                XCTAssertEqual(final.pendingCandidates.count, 1)
                try final.commitSyncOutput(output, connectionID: connection.id, jobs: [])
                XCTAssertEqual(final.pendingCandidates.count, 1, "Replay must deduplicate partially committed review items")
            }
        }
    }

    func testSyncKeepsPauseAndArchiveSettingsChangedWhileFetchWasRunning() throws {
        try withStore { store, _, _ in
            var current = MailConnection(provider: .microsoft, displayEmail: "qa@example.test",
                providerAccountStableID: "local-model-test", credentialKind: .oauth, keychainCredentialReference: "unused")
            current.isPaused = true
            current.outlookFolderCursors = [OutlookFolderCursor(folderStableID: "inbox", wellKnownName: "inbox")]
            try store.saveConnections([current])
            var stale = current; stale.isPaused = false
            stale.outlookFolderCursors.append(OutlookFolderCursor(folderStableID: "archive", wellKnownName: "archive", deltaLink: "stale"))
            let manager = MailTrackingManager(store: store)
            try manager.commitSyncOutput(MailSyncOutput(messages: [], connection: stale), connectionID: current.id, jobs: [])
            XCTAssertTrue(manager.connections[0].isPaused)
            XCTAssertFalse(manager.connections[0].outlookFolderCursors.contains { $0.wellKnownName == "archive" })
            let removed = UUID()
            try manager.commitSyncOutput(MailSyncOutput(messages: [try LocalMailImport.parse(raw())], connection: stale), connectionID: removed, jobs: [])
            XCTAssertTrue(manager.messages.isEmpty, "A disconnected account must not be resurrected by an in-flight fetch")
        }
    }

    func testExplicitCreateNewOverridesSuggestedMatchWithoutChangingExistingJob() throws {
        try withStore { store, _, data in
            let existing = Job(companyName: "Existing", position: "iOS", salary: "")
            try data.commitLocalJob(existing)
            var candidate = LocalMailImport.candidate(try LocalMailImport.parse(raw()), jobs: [])
            candidate.suggestedApplicationID = existing.id
            try store.saveCandidates([candidate])
            let manager = MailTrackingManager(store: store)
            XCTAssertTrue(data.acceptMailCandidate(candidate.id, selectedJobID: nil, useSuggestedJob: false,
                company: "New company", position: "Engineer", mailManager: manager))
            XCTAssertEqual(data.jobs.count, 2)
            XCTAssertTrue(try XCTUnwrap(data.jobs.first { $0.id == existing.id }).applicationEvents.isEmpty)
            XCTAssertEqual(data.jobs.first { $0.companyName == "New company" }?.applicationEvents.count, 1)
        }
    }
}

private final class LocalImportFaultStore: MailTrackingStore {
    let backing: ProtectedMailStore
    var failMessages = false
    var failCandidates = false
    var failConnections = false
    init(_ root: URL) { backing = ProtectedMailStore(directory: root) }
    func loadConnections() throws -> [MailConnection] { try backing.loadConnections() }
    func saveConnections(_ values: [MailConnection]) throws {
        if failConnections { throw CocoaError(.fileWriteOutOfSpace) }
        try backing.saveConnections(values)
    }
    func loadCandidates() throws -> [PendingMailCandidate] { try backing.loadCandidates() }
    func saveCandidates(_ values: [PendingMailCandidate]) throws {
        if failCandidates { throw CocoaError(.fileWriteOutOfSpace) }
        try backing.saveCandidates(values)
    }
    func loadMessages() throws -> [BrowsableMailMessage] { try backing.loadMessages() }
    func saveMessages(_ values: [BrowsableMailMessage]) throws {
        if failMessages { throw CocoaError(.fileWriteOutOfSpace) }
        try backing.saveMessages(values)
    }
}
