import XCTest
@testable import JobPal

@MainActor
final class MailCandidatePersistenceTests: XCTestCase {
    private func candidate(_ connection: UUID = UUID(), type: ApplicationEventType = .interview) -> PendingMailCandidate {
        PendingMailCandidate(mailConnectionID: connection, sourceLineageID: UUID(), provider: .qq,
                             immutableMessageID: UUID().uuidString, sourceMessageHash: UUID().uuidString,
                             receivedAt: Date(), suggestedEventType: type,
                             suggestedCompany: "邮件验证", suggestedPosition: "iOS")
    }

    private func withStore(_ body: (FailingMailStore, URL) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("MailCandidateTests-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try body(FailingMailStore(backing: ProtectedMailStore(directory: root)), root)
    }

    func testIgnoreAndNotJobMailPublishOnlyAfterSaveAndPersistOnReload() throws {
        try withStore { store, _ in
            let first = candidate(), second = candidate()
            try store.saveCandidates([first, second])
            let manager = MailTrackingManager(store: store)
            store.failCandidateWrites = true
            XCTAssertFalse(manager.ignoreCandidate(id: first.id, notJobMail: false))
            XCTAssertEqual(manager.pendingCandidates.count, 2)
            XCTAssertNotNil(manager.candidateActionError)
            XCTAssertEqual(try store.loadCandidates(), [first, second])
            manager.dismissCandidateActionError()
            XCTAssertNil(manager.candidateActionError)
            store.failCandidateWrites = false
            XCTAssertTrue(manager.ignoreCandidate(id: first.id, notJobMail: false))
            XCTAssertTrue(manager.ignoreCandidate(id: second.id, notJobMail: true))
            let reloaded = MailTrackingManager(store: store)
            XCTAssertTrue(reloaded.pendingCandidates.isEmpty)
            XCTAssertEqual(reloaded.candidate(id: first.id)?.state, .ignored)
            XCTAssertEqual(reloaded.candidate(id: second.id)?.state, .notJobMail)
        }
    }

    func testRemoveAndScopedClearKeepBothDiskAndUIOnFailure() throws {
        try withStore { store, _ in
            let first = candidate(), second = candidate()
            try store.saveCandidates([first, second])
            let manager = MailTrackingManager(store: store)
            store.failCandidateWrites = true
            XCTAssertFalse(manager.removeCandidate(id: first.id))
            XCTAssertFalse(manager.clearCandidates(connectionID: first.mailConnectionID))
            XCTAssertFalse(manager.clearCandidates())
            XCTAssertEqual(manager.candidates, [first, second])
            XCTAssertEqual(try store.loadCandidates(), [first, second])
            store.failCandidateWrites = false
            XCTAssertTrue(manager.clearCandidates(connectionID: first.mailConnectionID))
            XCTAssertEqual(MailTrackingManager(store: store).candidates, [second])
            XCTAssertTrue(manager.removeCandidate(id: second.id))
            XCTAssertTrue(MailTrackingManager(store: store).candidates.isEmpty)
        }
    }

    private func jobs(_ root: URL) throws -> DataManager {
        let name = "JobPal.MailCandidate." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        addTeardownBlock { defaults.removePersistentDomain(forName: name) }
        return DataManager(defaults: defaults, startServices: false, documentsDirectory: root)
    }

    func testConfirmCleanupFailureCanRetryAfterReloadWithoutDuplicateJobOrEvent() throws {
        try withStore { store, root in
            let value = candidate()
            try store.saveCandidates([value])
            let manager = MailTrackingManager(store: store)
            let data = try jobs(root)
            store.failCandidateWrites = true
            XCTAssertFalse(data.acceptMailCandidate(value.id, mailManager: manager))
            XCTAssertEqual(data.jobs.count, 1)
            XCTAssertEqual(data.jobs[0].applicationEvents.count, 1)
            XCTAssertNil(data.jobs[0].applicationDate, "面试邮件不能编造投递日期")
            XCTAssertNotNil(manager.candidate(id: value.id))
            let reloaded = DataManager(defaults: data.localDefaults, startServices: false, documentsDirectory: root)
            let reloadedMail = MailTrackingManager(store: store)
            store.failCandidateWrites = false
            XCTAssertTrue(reloaded.acceptMailCandidate(value.id, mailManager: reloadedMail))
            XCTAssertEqual(reloaded.jobs.count, 1)
            XCTAssertEqual(reloaded.jobs[0].applicationEvents.count, 1)
            XCTAssertTrue(MailTrackingManager(store: store).candidates.isEmpty)
        }
    }

    func testInvalidEventEncodingKeepsJobAndCandidateAndReportsFailure() throws {
        try withStore { store, root in
            var value = candidate(); value.classificationConfidence = .nan
            // Persist a valid candidate, then inject an invalid classification at
            // the store boundary to exercise the real job JSON encoder failure.
            var valid = value; valid.classificationConfidence = nil
            try store.saveCandidates([valid]); store.loadedOverride = [value]
            let manager = MailTrackingManager(store: store)
            let data = try jobs(root)
            XCTAssertFalse(data.acceptMailCandidate(value.id, mailManager: manager))
            XCTAssertTrue(data.jobs.isEmpty)
            XCTAssertEqual(manager.pendingCandidates.count, 1)
            XCTAssertNotNil(manager.candidateActionError)
            store.loadedOverride = nil
            XCTAssertEqual(try store.loadCandidates(), [valid])
        }
    }

    func testAppliedMailUpdatesExistingJobWithRealDateAndCannotBeConfirmedTwice() throws {
        try withStore { store, root in
            let data = try jobs(root)
            let job = Job(companyName: "已有公司", position: "岗位", salary: "")
            try data.commitLocalJob(job)
            var value = candidate(type: .applied); value.suggestedApplicationID = job.id
            try store.saveCandidates([value])
            let manager = MailTrackingManager(store: store)
            XCTAssertTrue(data.acceptMailCandidate(value.id, mailManager: manager))
            XCTAssertEqual(data.jobs.count, 1)
            XCTAssertEqual(data.jobs[0].detailedStage, .applied)
            XCTAssertEqual(data.jobs[0].applicationDate, value.receivedAt)
            XCTAssertFalse(data.acceptMailCandidate(value.id, mailManager: manager))
            let reload = DataManager(defaults: data.localDefaults, startServices: false, documentsDirectory: root)
            XCTAssertEqual(reload.jobs[0].applicationEvents.count, 1)
            XCTAssertEqual(reload.jobs[0].applicationDate, value.receivedAt)
        }
    }

    func testOlderConfirmedMailDoesNotOverrideNewerManualWithdrawal() throws {
        try withStore { store, root in
            let data = try jobs(root)
            var job = Job(companyName: "人工阶段", position: "岗位", salary: "")
            job.detailedStage = .withdrawn
            let manualTime = Date()
            job.applicationEvents = [ApplicationEvent(applicationID: job.id, eventType: .manualStageSet,
                occurredAt: manualTime, stageEffectiveAt: manualTime, sourceType: .manual, stage: .withdrawn)]
            try data.commitLocalJob(job)
            var value = candidate(type: .offer); value.suggestedApplicationID = job.id
            value.suggestedOccurredAt = manualTime.addingTimeInterval(-86400)
            try store.saveCandidates([value])
            XCTAssertTrue(data.acceptMailCandidate(value.id, mailManager: MailTrackingManager(store: store)))
            XCTAssertEqual(data.jobs[0].detailedStage, .withdrawn)
            XCTAssertEqual(data.jobs[0].applicationEvents.count, 2)
        }
    }

    func testCapacityBlocksNewJobButAllowsLinkingToExistingJob() throws {
        try withStore { store, root in
            let data = try jobs(root)
            for index in 0..<20 { try data.commitLocalJob(Job(companyName: "公司", position: "岗位\(index)", salary: "")) }
            let value = candidate()
            try store.saveCandidates([value])
            let manager = MailTrackingManager(store: store)
            XCTAssertFalse(data.acceptMailCandidate(value.id, mailManager: manager))
            XCTAssertNotNil(manager.candidateActionError)
            XCTAssertEqual(manager.pendingCandidates.count, 1)
            XCTAssertEqual(data.jobs.count, 20)
            XCTAssertTrue(data.acceptMailCandidate(value.id, selectedJobID: data.jobs[0].id, mailManager: manager))
            XCTAssertEqual(data.jobs.count, 20)
            XCTAssertEqual(data.jobs[0].applicationEvents.count, 1)
        }
    }

    func testBatchStopsAtFailureAndKeepsErrorUntilRetry() throws {
        try withStore { store, root in
            let first = candidate(), second = candidate()
            try store.saveCandidates([first, second])
            var invalid = first; invalid.classificationConfidence = .nan
            store.loadedOverride = [invalid, second]
            let manager = MailTrackingManager(store: store), data = try jobs(root)
            XCTAssertEqual(data.acceptSafeMailCandidates([first.id, second.id], mailManager: manager), 0)
            XCTAssertTrue(data.jobs.isEmpty, "后续项目不能遮蔽前一个失败")
            XCTAssertNotNil(manager.candidateActionError)
            XCTAssertEqual(manager.pendingCandidates.count, 2)
            store.loadedOverride = nil
            let retry = MailTrackingManager(store: store)
            XCTAssertEqual(data.acceptSafeMailCandidates([first.id, second.id], mailManager: retry), 2)
            XCTAssertEqual(data.jobs.count, 2)
            XCTAssertTrue(MailTrackingManager(store: store).candidates.isEmpty)
        }
    }

    func testExistingArchivedOrMissingTargetIsNeverRecreated() throws {
        try withStore { store, root in
            var value = candidate(); value.suggestedApplicationID = UUID()
            try store.saveCandidates([value])
            let manager = MailTrackingManager(store: store), data = try jobs(root)
            XCTAssertFalse(data.acceptMailCandidate(value.id, mailManager: manager))
            XCTAssertTrue(data.jobs.isEmpty)
            var job = Job(companyName: "已归档", position: "岗位", salary: "", isArchived: true)
            job.id = value.suggestedApplicationID!
            try data.commitLocalJob(job)
            XCTAssertFalse(data.acceptMailCandidate(value.id, mailManager: manager))
            XCTAssertEqual(data.jobs.count, 1)
            XCTAssertTrue(data.jobs[0].applicationEvents.isEmpty)
        }
    }
}

private final class FailingMailStore: MailTrackingStore {
    let backing: ProtectedMailStore
    var failCandidateWrites = false
    var loadedOverride: [PendingMailCandidate]?
    init(backing: ProtectedMailStore) { self.backing = backing }
    func loadConnections() throws -> [MailConnection] { try backing.loadConnections() }
    func saveConnections(_ values: [MailConnection]) throws { try backing.saveConnections(values) }
    func loadCandidates() throws -> [PendingMailCandidate] { try loadedOverride ?? backing.loadCandidates() }
    func saveCandidates(_ values: [PendingMailCandidate]) throws {
        if failCandidateWrites { throw CocoaError(.fileWriteOutOfSpace) }
        try backing.saveCandidates(values)
    }
    func loadMessages() throws -> [BrowsableMailMessage] { try backing.loadMessages() }
    func saveMessages(_ values: [BrowsableMailMessage]) throws { try backing.saveMessages(values) }
}
