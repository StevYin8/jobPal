import XCTest
@testable import JobPal

final class ApplicationTrackingTests: XCTestCase {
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
