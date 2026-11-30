import XCTest
import UserNotifications
@testable import JobPal

final class ApplicationTrackingTests: XCTestCase {
    @MainActor
    func testAuthorizedSystemReminderIsDeliveredAndCanBeCleared() async throws {
        let center = UNUserNotificationCenter.current()
        let status = await center.notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional else {
            throw XCTSkip("需先在专用模拟器通过真实系统弹窗授权；不自动改变系统权限")
        }
        let action = NextAction(applicationID: UUID(), title: "JoJo 本地通知送达验证", dueAt: Date().addingTimeInterval(8),
                                timeZoneIdentifier: TimeZone.current.identifier, reminderOffsetsSeconds: [0])
        let identifiers: [String] = await withCheckedContinuation { continuation in
            NextActionNotificationManager.schedule(action, company: "JoJo QA", position: "通知验证") { continuation.resume(returning: $0) }
        }
        defer { NextActionNotificationManager.cancel(identifiers) }
        XCTAssertEqual(identifiers.count, 1)
        let pending = await center.pendingNotificationRequests()
        XCTAssertTrue(pending.contains { identifiers.contains($0.identifier) })
        try await Task.sleep(for: .seconds(10))
        let delivered = await center.deliveredNotifications()
        XCTAssertTrue(delivered.contains { identifiers.contains($0.request.identifier) }, "必须由系统实际送达，不能以提交请求代替送达")
        NextActionNotificationManager.cancel(identifiers)
        let remaining = await center.deliveredNotifications()
        XCTAssertFalse(remaining.contains { identifiers.contains($0.request.identifier) })
    }

    func testReminderRequestsUseEnteredTimeZoneAndExcludePastDuplicateAndInvalidOffsets() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let action = NextAction(applicationID: UUID(), title: "准备面试", dueAt: now.addingTimeInterval(7_200),
                                timeZoneIdentifier: "Asia/Shanghai", reminderOffsetsSeconds: [3_600, 3_600, -1, 86_400])
        let requests = NextActionNotificationManager.requests(for: action, company: "公司", position: "设计师", now: now)
        XCTAssertEqual(requests.count, 1)
        let request = try XCTUnwrap(requests.first)
        XCTAssertEqual(request.content.body, "准备面试")
        let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
        XCTAssertFalse(trigger.repeats)
        XCTAssertEqual(trigger.dateComponents.timeZone?.identifier, "Asia/Shanghai")
        XCTAssertEqual(trigger.dateComponents.date, now.addingTimeInterval(3_600))
    }

    func testReminderAttemptsHaveSeparateIDsAndCompletedOrUndatedActionsNeverSchedule() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var action = NextAction(applicationID: UUID(), title: "回复", dueAt: now.addingTimeInterval(7_200),
                                timeZoneIdentifier: nil, reminderOffsetsSeconds: [3_600])
        let first = NextActionNotificationManager.requests(for: action, company: "公司", position: "岗位", now: now)
        let second = NextActionNotificationManager.requests(for: action, company: "公司", position: "岗位", now: now)
        XCTAssertEqual(first.count, 1)
        XCTAssertEqual(second.count, 1)
        XCTAssertTrue(Set(first.map(\.identifier)).isDisjoint(with: Set(second.map(\.identifier))))
        action.isCompleted = true
        XCTAssertTrue(NextActionNotificationManager.requests(for: action, company: "", position: "", now: now).isEmpty)
        action.isCompleted = false; action.dueAt = nil
        XCTAssertTrue(NextActionNotificationManager.requests(for: action, company: "", position: "", now: now).isEmpty)
    }
    func testLegacyStatusMigrationKeepsExpectedBaseStage() {
        XCTAssertEqual(ApplicationStage.migrated(from: .wishlist), .saved)
        XCTAssertEqual(ApplicationStage.migrated(from: .interviewing), .interview)
        XCTAssertEqual(ApplicationStage.migrated(from: .offer), .offer)
    }

    func testManualEventWinsAtSameEffectiveTime() {
        let applicationID = UUID()
        let time = Date()
        let mail = ApplicationEvent(applicationID: applicationID, eventType: .interview, occurredAt: time, stageEffectiveAt: time, sourceType: .confirmedMail)
        let manual = ApplicationEvent(applicationID: applicationID, eventType: .manualStageSet, occurredAt: time, stageEffectiveAt: time, sourceType: .manual, stage: .withdrawn)
        XCTAssertEqual(ApplicationEventReducer.projectedStage(events: [manual, mail], fallback: .saved), .withdrawn)
    }

    func testReversalInvalidatesSupersedeChain() {
        let applicationID = UUID()
        let first = ApplicationEvent(applicationID: applicationID, eventType: .applied, occurredAt: Date(), stageEffectiveAt: Date(), sourceType: .confirmedMail)
        let correction = ApplicationEvent(applicationID: applicationID, eventType: .interview, occurredAt: Date(), stageEffectiveAt: Date().addingTimeInterval(1), sourceType: .confirmedMail, supersedesEventID: first.id)
        let reversal = ApplicationEvent(applicationID: applicationID, eventType: .note, occurredAt: Date(), stageEffectiveAt: nil, sourceType: .manual, reversesEventID: first.id)
        XCTAssertEqual(ApplicationEventReducer.projectedStage(events: [first, correction, reversal], fallback: .saved), .saved)
    }

    func testUnknownSavedTabFallsBackToHome() {
        XCTAssertEqual(NavigationCoordinator.migratedTab(1), 0)
        XCTAssertEqual(NavigationCoordinator.migratedTab(2), 0)
        XCTAssertEqual(NavigationCoordinator.migratedTab(99), 0)
        XCTAssertEqual(NavigationCoordinator.migratedTab(3), 3)
        XCTAssertEqual(NavigationCoordinator.migratedTab(4), 4)
        XCTAssertEqual(NavigationCoordinator.migratedTab(NavigationCoordinator.mailTab), NavigationCoordinator.mailTab)
    }

    func testLegacyJobDecodesWithoutChangingID() throws {
        let id = UUID()
        let legacy: [String: Any] = [
            "id": id.uuidString,
            "companyName": "Example",
            "position": "iOS Engineer",
            "status": "interviewing",
            "interviews": [],
            "salary": "",
            "isFavorite": false,
            "isPinned": false,
            "isArchived": false,
            "descriptionType": "text"
        ]
        let data = try JSONSerialization.data(withJSONObject: legacy)
        let decoded = try JSONDecoder().decode(Job.self, from: data)
        XCTAssertEqual(decoded.id, id)
        XCTAssertEqual(decoded.detailedStage, .interview)
        XCTAssertEqual(decoded.migrationVersion, 1)
        XCTAssertTrue(decoded.applicationEvents.isEmpty)
    }

    func testMailClassifierRecognizesEnglishAndChineseEvents() {
        let offer = MailMessageEnvelope(
            immutableMessageID: "gmail-1", sender: "recruiting@example.com",
            subject: "Your job offer", receivedAt: Date(), bodyText: "We are pleased to share your offer letter.", links: []
        )
        let assessment = MailMessageEnvelope(
            immutableMessageID: "gmail-2", sender: "noreply@hirevue.com",
            subject: "在线测评邀请", receivedAt: Date(), bodyText: "请在本周完成在线测试", links: []
        )
        XCTAssertEqual(MailRuleEngine.classify(offer).eventType, .offer)
        XCTAssertEqual(MailRuleEngine.classify(assessment).eventType, .assessment)
    }

    func testProviderNativeImmutableIDIsUsedForOAuthDeduplication() throws {
        let connection = MailConnection(
            provider: .gmail, displayEmail: "a@example.com", providerAccountStableID: "google-sub",
            credentialKind: .oauth, keychainCredentialReference: "test"
        )
        let message = MailMessageEnvelope(
            immutableMessageID: "gmail-api-id", internetMessageID: "<rfc@example.com>",
            sender: "jobs@example.com", subject: "Application received", receivedAt: Date(),
            bodyText: "Thank you for applying", links: []
        )
        let candidate = try XCTUnwrap(MailRuleEngine.makeCandidate(message: message, connection: connection, jobs: []))
        XCTAssertEqual(candidate.immutableMessageID, "gmail-api-id")
        XCTAssertEqual(candidate.sourceMessageHash, SourceMessageHasher.hash(provider: .gmail, stableAccountID: "google-sub", immutableMessageID: "gmail-api-id"))
    }

    func testRFCMessageIDIsPreferredForIMAPDeduplication() throws {
        let connection = MailConnection(
            provider: .qq, displayEmail: "a@qq.com", providerAccountStableID: "a@qq.com",
            credentialKind: .imapAuthorizationCode, keychainCredentialReference: "test"
        )
        let message = MailMessageEnvelope(
            immutableMessageID: "inbox:42:900", internetMessageID: "<stable@example.com>",
            sender: "jobs@example.com", subject: "面试邀请", receivedAt: Date(), bodyText: "请安排面试", links: []
        )
        let candidate = try XCTUnwrap(MailRuleEngine.makeCandidate(message: message, connection: connection, jobs: []))
        XCTAssertEqual(candidate.immutableMessageID, "<stable@example.com>")
    }

    func testCustomWorkflowReferencesRoundTrip() throws {
        let workflowID = UUID()
        let stageID = UUID()
        let job = Job(companyName: "Example", position: "Engineer", salary: "", customWorkflowID: workflowID, customStageID: stageID)
        let decoded = try JSONDecoder().decode(Job.self, from: JSONEncoder().encode(job))
        XCTAssertEqual(decoded.customWorkflowID, workflowID)
        XCTAssertEqual(decoded.customStageID, stageID)
    }
    func testIMAPSearchIncludesLastUIDBeforeCRLF() {
        XCTAssertEqual(IMAPReadOnlySession.searchUIDs("* SEARCH 5 12 99\r\nJ0001 OK completed"), [5, 12, 99])
        XCTAssertEqual(IMAPReadOnlySession.searchUIDs("* SEARCH\r\nJ0001 OK completed"), [])
    }

    func testIMAPMailboxUsesModifiedUTF7() {
        XCTAssertEqual(IMAPReadOnlySession.encodedMailbox("INBOX"), "INBOX")
        XCTAssertEqual(IMAPReadOnlySession.encodedMailbox("A&B"), "A&-B")
        XCTAssertEqual(IMAPReadOnlySession.encodedMailbox("垃圾邮件"), "&V4NXPpCuTvY-")
    }

    func testIMAPProviderRejectsMalformedAccount() {
        let config = ProviderConfig.bundled[.qq]!
        XCTAssertTrue(config.accepts(email: "123@qq.com"))
        XCTAssertFalse(config.accepts(email: "123@@qq.com"))
        XCTAssertFalse(config.accepts(email: "@qq.com"))
        XCTAssertFalse(config.accepts(email: "123@163.com"))
    }
    func testLegacyConnectionHasNoBrowsableSnapshot() throws {
        let connection = MailConnection(provider: .qq, displayEmail: "test@qq.com",
                                        providerAccountStableID: "test", credentialKind: .imapAuthorizationCode,
                                        keychainCredentialReference: "test")
        let data = try JSONEncoder().encode(connection)
        let decoded = try JSONDecoder().decode(MailConnection.self, from: data)
        XCTAssertNil(decoded.mailboxSnapshotVersion)
    }

    func testBrowsableMessageRoundTripPreservesBody() throws {
        let item = BrowsableMailMessage(connectionID: UUID(), message: MailMessageEnvelope(
            immutableMessageID: "1", sender: "test@example.com", subject: "普通邮件",
            receivedAt: Date(), bodyText: "可以浏览的正文", links: []))
        let data = try JSONEncoder().encode(item)
        XCTAssertEqual(try JSONDecoder().decode(BrowsableMailMessage.self, from: data), item)
    }
}

/// Isolated protected storage; no account, keychain credentials or provider requests.
@MainActor
final class LocalMailConfirmationTests: XCTestCase {
    private var root: URL!
    private var defaults: UserDefaults!
    private var suite: String!
    private var store: ProtectedMailStore!
    private var dataManager: DataManager!

    override func setUpWithError() throws {
        suite = "JobPal.mail.confirmation.\(UUID())"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        root = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        store = ProtectedMailStore(directory: root.appendingPathComponent("mail"))
        dataManager = DataManager(defaults: defaults, startServices: false, documentsDirectory: root)
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suite)
        if FileManager.default.fileExists(atPath: root.path) { try FileManager.default.removeItem(at: root) }
    }

    private func candidate(suggestedJob: UUID? = nil) -> PendingMailCandidate {
        PendingMailCandidate(mailConnectionID: UUID(), sourceLineageID: UUID(), provider: .qq,
            immutableMessageID: UUID().uuidString, sourceMessageHash: UUID().uuidString,
            receivedAt: Date(), suggestedEventType: .interview, suggestedApplicationID: suggestedJob,
            suggestedCompany: "推荐公司", suggestedPosition: "推荐职位")
    }

    func testExplicitCreateDoesNotUpdateSuggestedJobAndPersistsAfterReload() throws {
        let existing = Job(companyName: "已有公司", position: "岗位", salary: "")
        dataManager.addJob(existing)
        let candidate = candidate(suggestedJob: existing.id)
        try store.saveCandidates([candidate])
        let mail = MailTrackingManager(store: store)
        XCTAssertTrue(dataManager.acceptMailCandidate(candidate.id, company: "新公司", position: "新岗位",
            useSuggestedJob: false, mailManager: mail))
        XCTAssertEqual(dataManager.jobs.count, 2)
        XCTAssertEqual(dataManager.getJob(byId: existing.id)?.applicationEvents.count, 1)
        let reloaded = DataManager(defaults: defaults, startServices: false, documentsDirectory: root)
        let created = try XCTUnwrap(reloaded.jobs.first { $0.companyName == "新公司" })
        XCTAssertEqual(created.applicationEvents.first?.sourceMessageHash, candidate.sourceMessageHash)
        XCTAssertTrue(try store.loadCandidates().isEmpty)
    }

    func testRepeatedCandidateCannotAppendDuplicateEventEvenAfterReload() throws {
        let existing = Job(companyName: "公司", position: "岗位", salary: "")
        dataManager.addJob(existing)
        let first = candidate(suggestedJob: existing.id)
        var duplicate = first; duplicate.id = UUID()
        try store.saveCandidates([first, duplicate])
        let mail = MailTrackingManager(store: store)
        XCTAssertTrue(dataManager.acceptMailCandidate(first.id, mailManager: mail))
        let reloaded = DataManager(defaults: defaults, startServices: false, documentsDirectory: root)
        XCTAssertTrue(reloaded.acceptMailCandidate(duplicate.id, mailManager: MailTrackingManager(store: store)))
        XCTAssertEqual(reloaded.getJob(byId: existing.id)?.applicationEvents.filter {
            $0.sourceMessageHash == first.sourceMessageHash
        }.count, 1)
    }

    func testConfirmedRescheduleUpdatesOnlyTheSelectedInterviewAndPersists() throws {
        let job = Job(companyName: "公司", position: "设计师", salary: "")
        dataManager.addJob(job)
        let calendar = Calendar.current
        let day = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: Date())))
        let proposedStart = try XCTUnwrap(calendar.date(bySettingHour: 15, minute: 30, second: 0, of: day))
        let selected = Interview(jobId: job.id, companyName: job.companyName, jobTitle: job.position,
                                 date: day, startTime: "14:30", endTime: "15:15", location: "",
                                 type: .video, customTypeName: "Portfolio", notes: "")
        let other = Interview(jobId: job.id, companyName: job.companyName, jobTitle: job.position,
                              date: day, startTime: "16:30", endTime: "17:15", location: "",
                              type: .video, customTypeName: "Panel", notes: "")
        dataManager.addInterview(selected)
        dataManager.addInterview(other)
        var draft = candidate(suggestedJob: job.id)
        draft.suggestedEventType = .interviewRescheduled
        try store.saveCandidates([draft])
        let mail = MailTrackingManager(store: store)

        XCTAssertFalse(dataManager.acceptMailCandidate(draft.id, rescheduleInterviewID: UUID(),
                                                        rescheduleStart: proposedStart, mailManager: mail))
        XCTAssertEqual(mail.pendingCandidates.first?.id, draft.id)
        XCTAssertTrue(dataManager.acceptMailCandidate(draft.id, rescheduleInterviewID: selected.id,
                                                       rescheduleStart: proposedStart, mailManager: mail))

        let reloaded = DataManager(defaults: defaults, startServices: false, documentsDirectory: root)
        let updated = try XCTUnwrap(reloaded.getInterview(byId: selected.id))
        XCTAssertEqual(updated.startTime, "15:30")
        XCTAssertEqual(updated.endTime, "16:15")
        XCTAssertEqual(updated.status, .rescheduled)
        XCTAssertEqual(reloaded.getInterview(byId: other.id)?.startTime, "16:30")
        XCTAssertEqual(reloaded.getJob(byId: job.id)?.interviews.first { $0.id == selected.id }?.startTime, "15:30")
        XCTAssertTrue(mail.pendingCandidates.isEmpty)
    }

    func testIgnoredMissingAndArchivedTargetsRemainUnchanged() throws {
        let existing = Job(companyName: "公司", position: "岗位", salary: "")
        dataManager.addJob(existing)
        dataManager.archiveJob(existing)
        let original = try XCTUnwrap(dataManager.getJob(byId: existing.id))
        let archived = candidate(suggestedJob: existing.id)
        let missing = candidate(suggestedJob: UUID())
        var ignored = candidate(); ignored.state = .ignored
        try store.saveCandidates([archived, missing, ignored])
        let mail = MailTrackingManager(store: store)
        for item in [archived, missing, ignored] {
            XCTAssertFalse(dataManager.acceptMailCandidate(item.id, mailManager: mail))
        }
        XCTAssertEqual(dataManager.jobs.count, 1)
        let unchanged = try XCTUnwrap(dataManager.getJob(byId: existing.id))
        XCTAssertEqual(unchanged.applicationEvents, original.applicationEvents)
        XCTAssertEqual(unchanged.detailedStage, original.detailedStage)
        XCTAssertTrue(unchanged.isArchived)
        XCTAssertEqual(try store.loadCandidates().count, 3)
    }

    func testQuotaBlocksOnlyNewRecordAndKeepsCandidateForRetry() throws {
        for index in 0..<MembershipPolicy.freeActiveJobLimit {
            dataManager.addJob(Job(companyName: "公司\(index)", position: "岗位", salary: ""))
        }
        let candidate = candidate()
        try store.saveCandidates([candidate])
        let mail = MailTrackingManager(store: store)
        XCTAssertFalse(dataManager.acceptMailCandidate(candidate.id, useSuggestedJob: false, mailManager: mail))
        XCTAssertEqual(mail.pendingCandidates.count, 1)
        let target = try XCTUnwrap(dataManager.jobs.first)
        XCTAssertTrue(dataManager.acceptMailCandidate(candidate.id, selectedJobID: target.id, useSuggestedJob: false, mailManager: mail))
        XCTAssertEqual(dataManager.jobs.count, MembershipPolicy.freeActiveJobLimit)
        XCTAssertTrue(mail.pendingCandidates.isEmpty)
    }
    func testLocalImportWaitsForConfirmationAndRetainsOriginalAfterIgnoreAndReload() throws {
        let mail = MailTrackingManager(store: store)
        try mail.importLocalMail(sender: "recruiter@example.com", subject: "面试邀请", body: "请准备作品集。", receivedAt: Date(), jobs: [])
        XCTAssertTrue(dataManager.jobs.isEmpty)
        let pending = try XCTUnwrap(mail.pendingCandidates.first)
        XCTAssertEqual(pending.provider, .local)
        XCTAssertTrue(mail.connections.isEmpty)
        XCTAssertEqual(mail.messages.first?.message.bodyText, "请准备作品集。")
        XCTAssertTrue(mail.ignoreCandidate(id: pending.id, notJobMail: false))
        let reloaded = MailTrackingManager(store: store)
        XCTAssertTrue(reloaded.pendingCandidates.isEmpty)
        XCTAssertEqual(reloaded.messages.count, 1)
        XCTAssertThrowsError(try reloaded.importLocalMail(sender: "recruiter@example.com", subject: "面试邀请", body: "请准备作品集。", receivedAt: Date(), jobs: []))
    }

    func testLocalAcceptanceKeepsOriginalButDoesNotReappearAfterReload() throws {
        let mail = MailTrackingManager(store: store)
        try mail.importLocalMail(sender: "hr@example.com", subject: "Hello", body: "招聘沟通", receivedAt: Date(), jobs: [])
        let pending = try XCTUnwrap(mail.pendingCandidates.first)
        XCTAssertTrue(dataManager.acceptMailCandidate(pending.id, company: "公司", position: "岗位", useSuggestedJob: false, mailManager: mail))
        let reloaded = MailTrackingManager(store: store)
        XCTAssertTrue(reloaded.pendingCandidates.isEmpty)
        XCTAssertEqual(reloaded.messages.first?.message.bodyText, "招聘沟通")
        XCTAssertEqual(dataManager.jobs.count, 1)
    }

    func testUnreadableLocalMailOriginalCannotBeOverwritten() throws {
        try FileManager.default.createDirectory(at: root.appendingPathComponent("mail"), withIntermediateDirectories: true)
        let url = root.appendingPathComponent("mail/local-imports.json")
        let original = Data("broken local mail".utf8)
        try original.write(to: url)
        let mail = MailTrackingManager(store: store)
        XCTAssertThrowsError(try mail.importLocalMail(sender: "a", subject: "b", body: "c", receivedAt: Date(), jobs: []))
        XCTAssertEqual(try Data(contentsOf: url), original)
        XCTAssertTrue(mail.messages.isEmpty)
    }

    func testFailedLocalImportDoesNotPublishSuccessAndCanRetry() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let obstruction = root.appendingPathComponent("mail")
        try Data("file instead of directory".utf8).write(to: obstruction)
        // Read failure deliberately protects the unreadable original. A fresh manager can retry after repair.
        let mail = MailTrackingManager(store: store)
        XCTAssertThrowsError(try mail.importLocalMail(sender: "a", subject: "b", body: "c", receivedAt: Date(), jobs: []))
        XCTAssertTrue(mail.pendingCandidates.isEmpty)
        XCTAssertTrue(mail.messages.isEmpty)
        try FileManager.default.removeItem(at: obstruction)
        let repaired = MailTrackingManager(store: store)
        try repaired.importLocalMail(sender: "a", subject: "b", body: "c", receivedAt: Date(), jobs: [])
        XCTAssertEqual(repaired.pendingCandidates.count, 1)
        XCTAssertEqual(repaired.messages.count, 1)
    }

    func testJobEncodingFailureKeepsPendingMailAndStoredRecord() throws {
        let existing = Job(companyName: "公司", position: "岗位", salary: "")
        dataManager.addJob(existing)
        let before = defaults.data(forKey: "savedJobs")
        let candidate = candidate(suggestedJob: existing.id)
        try store.saveCandidates([candidate])
        let mail = MailTrackingManager(store: store)
        dataManager.jobs[0].applicationEvents[0].confidence = .nan
        XCTAssertFalse(dataManager.acceptMailCandidate(candidate.id, mailManager: mail))
        XCTAssertEqual(dataManager.jobs[0].applicationEvents.count, 1)
        XCTAssertEqual(defaults.data(forKey: "savedJobs"), before)
        XCTAssertEqual(mail.pendingCandidates.count, 1)
    }

    func testBlankAndOversizedLocalMailNeverWritesOrPublishes() throws {
        let mail = MailTrackingManager(store: store)
        XCTAssertThrowsError(try mail.importLocalMail(sender: " ", subject: "主题", body: "正文", receivedAt: Date(), jobs: []))
        XCTAssertThrowsError(try mail.importLocalMail(sender: "hr@example.com", subject: "主题", body: String(repeating: "x", count: 1_048_577), receivedAt: Date(), jobs: []))
        XCTAssertTrue(mail.messages.isEmpty)
        XCTAssertTrue(mail.pendingCandidates.isEmpty)
        XCTAssertTrue(try store.loadLocalImports().isEmpty)
    }

    func testLocalDecisionDoesNotOverwriteUnreadableMailboxConfiguration() throws {
        let mail = MailTrackingManager(store: store)
        try mail.importLocalMail(sender: "hr@example.com", subject: "主题", body: "正文", receivedAt: Date(), jobs: [])
        let url = root.appendingPathComponent("mail/connections.json")
        let original = Data("unreadable connection configuration".utf8)
        try original.write(to: url)
        let reloaded = MailTrackingManager(store: store)
        let pending = try XCTUnwrap(reloaded.pendingCandidates.first)
        XCTAssertTrue(reloaded.ignoreCandidate(id: pending.id, notJobMail: true))
        XCTAssertEqual(try Data(contentsOf: url), original)
        XCTAssertTrue(MailTrackingManager(store: store).pendingCandidates.isEmpty)
    }

}


final class LocalAnalyticsSnapshotTests: XCTestCase {
    private func interview(job: Job, date: Date, status: InterviewStatus = .scheduled) -> Interview {
        Interview(jobId: job.id, companyName: job.companyName, jobTitle: job.position, date: date,
            startTime: "10:00", endTime: "11:00", location: "线上", type: .video, status: status, customTypeName: "", notes: "")
    }

    func testCountsExcludeArchivedOrphanAndCanceledWithoutInferringOfferInterview() {
        let now = Date()
        let offer = Job(companyName: "无面试的 Offer", position: "岗位", status: .offer, salary: "", detailedStage: .offer)
        let active = Job(companyName: "有面试", position: "岗位", salary: "")
        var archived = Job(companyName: "归档", position: "岗位", salary: ""); archived.isArchived = true
        let orphan = Job(companyName: "不存在", position: "岗位", salary: "")
        let snapshot = LocalAnalyticsSnapshot(jobs: [offer, active, archived], interviews: [
            interview(job: active, date: now), interview(job: active, date: now, status: .completed),
            interview(job: active, date: now, status: .canceled), interview(job: archived, date: now), interview(job: orphan, date: now)
        ], now: now)
        XCTAssertEqual(snapshot.records(.all).count, 2)
        XCTAssertEqual(snapshot.records(.stage(.offer)).map(\.id), [offer.id])
        XCTAssertEqual(snapshot.records(.withInterview).map(\.id), [active.id])
        XCTAssertEqual(snapshot.records(.completedInterview).map(\.id), [active.id])
        XCTAssertEqual(snapshot.interviewCount(on: now), 2)
        XCTAssertEqual(snapshot.records(.interviewDay(now)).count, 1)
    }

    func testDateCountsUseEnteredDateWithCalendarBoundariesAndNeverCreationDate() throws {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 8 * 3600))
        let today = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 17)))
        let yesterday = try XCTUnwrap(calendar.date(byAdding: .second, value: -1, to: today))
        let dated = Job(companyName: "昨天投递", position: "岗位", applicationDate: yesterday, salary: "")
        let undated = Job(companyName: "未填写日期", position: "岗位", salary: "")
        let snapshot = LocalAnalyticsSnapshot(jobs: [dated, undated], interviews: [], now: today, calendar: calendar)
        XCTAssertTrue(snapshot.records(.appliedDay(today)).isEmpty)
        XCTAssertEqual(snapshot.records(.appliedDay(yesterday)).map(\.id), [dated.id])
        XCTAssertEqual(snapshot.days.count, 7)
        XCTAssertEqual(snapshot.days.last, today)
    }
}

@MainActor
final class LocalWorkflowProtectionTests: XCTestCase {
    private var cleanup: [() -> Void] = []
    override func tearDown() { cleanup.reversed().forEach { $0() }; cleanup = []; super.tearDown() }
    private func stores() throws -> (UserDefaults, CustomWorkflowManager, DataManager) {
        let suite = "JobPal.workflow.test.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        cleanup.append { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: root) }
        return (defaults, CustomWorkflowManager(defaults: defaults), DataManager(defaults: defaults, startServices: false, documentsDirectory: root))
    }
    private func workflow() -> CustomWorkflow {
        CustomWorkflow(name: " 自定义流程 ", stages: [CustomWorkflowStage(name: " 面试 ", mappedEventTypes: [.interview], legacyStatus: .interviewing, order: 9)])
    }
    func testCorruptWorkflowOriginalIsProtectedUntilValidStorageIsRestored() throws {
        let (defaults, manager, _) = try stores()
        let original = Data("broken workflow".utf8)
        defaults.set(original, forKey: "jobpal.customWorkflows.v1")
        manager.reloadFromLocalStorage()
        XCTAssertTrue(manager.localReadFailed)
        XCTAssertFalse(manager.save(workflow()))
        XCTAssertFalse(manager.delete(workflow()))
        XCTAssertEqual(defaults.data(forKey: "jobpal.customWorkflows.v1"), original)
        defaults.set(try JSONEncoder().encode([CustomWorkflow]()), forKey: "jobpal.customWorkflows.v1")
        manager.reloadFromLocalStorage()
        XCTAssertFalse(manager.localReadFailed)
        XCTAssertTrue(manager.save(workflow()))
        XCTAssertEqual(manager.workflows.first?.name, "自定义流程")
        XCTAssertEqual(manager.workflows.first?.stages.first?.order, 0)
    }
    func testDuplicateStageIDsCannotOverwriteSavedWorkflow() throws {
        let (defaults, manager, _) = try stores()
        var workflow = workflow()
        XCTAssertTrue(manager.save(workflow))
        let before = defaults.data(forKey: "jobpal.customWorkflows.v1")
        workflow.stages.append(workflow.stages[0])
        XCTAssertFalse(manager.save(workflow))
        XCTAssertEqual(defaults.data(forKey: "jobpal.customWorkflows.v1"), before)
    }
    func testDetachPreservesStageAndHistoryAndEncodingFailureDoesNotPartiallyDetach() throws {
        let (defaults, manager, data) = try stores()
        let workflow = workflow(); XCTAssertTrue(manager.save(workflow))
        let job = Job(companyName: "关联职位", position: "岗位", status: .interviewing, salary: "",
            customWorkflowID: workflow.id, customStageID: workflow.stages[0].id, detailedStage: .interview)
        data.addJob(job)
        let before = defaults.data(forKey: "savedJobs")
        data.jobs[0].applicationEvents[0].confidence = .nan
        XCTAssertThrowsError(try data.detachLocalWorkflow(workflow.id))
        XCTAssertEqual(data.jobs[0].customWorkflowID, workflow.id)
        XCTAssertEqual(defaults.data(forKey: "savedJobs"), before)
        data.jobs[0].applicationEvents[0].confidence = nil
        let history = data.jobs[0].applicationEvents
        try data.detachLocalWorkflow(workflow.id)
        XCTAssertNil(data.jobs[0].customWorkflowID)
        XCTAssertEqual(data.jobs[0].detailedStage, .interview)
        XCTAssertEqual(data.jobs[0].applicationEvents, history)
    }
}
