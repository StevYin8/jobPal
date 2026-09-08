import XCTest
@testable import JobPal

final class ApplicationTrackingTests: XCTestCase {
    func testMailProviderAvailabilityRequiresBothReleaseFlagAndOAuthConfiguration() throws {
        let disabled = try makeBundle(info: ["JOBPAL_ENABLE_GMAIL": false])
        XCTAssertEqual(TrackerFeatureFlags.mailProviderAvailability(.gmail, bundle: disabled), .disabled)

        let missingConfiguration = try makeBundle(info: ["JOBPAL_ENABLE_GMAIL": true])
        XCTAssertEqual(TrackerFeatureFlags.mailProviderAvailability(.gmail, bundle: missingConfiguration), .configurationMissing)

        let missingCallbackRegistration = try makeBundle(info: [
            "JOBPAL_ENABLE_GMAIL": true,
            "JOBPAL_GOOGLE_CLIENT_ID": "client-id.apps.googleusercontent.com",
            "JOBPAL_GOOGLE_REDIRECT_URI": "com.googleusercontent.apps.client-id:/oauthredirect"
        ])
        XCTAssertEqual(TrackerFeatureFlags.mailProviderAvailability(.gmail, bundle: missingCallbackRegistration), .configurationMissing)

        let configured = try makeBundle(info: [
            "JOBPAL_ENABLE_GMAIL": true,
            "JOBPAL_GOOGLE_CLIENT_ID": "client-id.apps.googleusercontent.com",
            "JOBPAL_GOOGLE_REDIRECT_URI": "com.googleusercontent.apps.client-id:/oauthredirect",
            "CFBundleURLTypes": [["CFBundleURLSchemes": ["com.googleusercontent.apps.client-id"]]]
        ])
        XCTAssertEqual(TrackerFeatureFlags.mailProviderAvailability(.gmail, bundle: configured), .available)
    }

    func testIMAPProviderDoesNotRequireOAuthConfiguration() throws {
        let configured = try makeBundle(info: ["JOBPAL_ENABLE_QQ": true])
        XCTAssertEqual(TrackerFeatureFlags.mailProviderAvailability(.qq, bundle: configured), .available)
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

    func testMailLookbackAllowsOnlySupportedWindows() {
        var connection = MailConnection(
            provider: .gmail, displayEmail: "a@example.com", providerAccountStableID: "google-sub",
            credentialKind: .oauth, keychainCredentialReference: "test", initialLookbackDays: 180
        )
        XCTAssertEqual(connection.normalizedLookbackDays, 180)
        connection.initialLookbackDays = 42
        XCTAssertEqual(connection.normalizedLookbackDays, 90)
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

    func testCandidateStoresOnlyHashedThreadAndExclusionReferences() throws {
        let connection = MailConnection(
            provider: .gmail, displayEmail: "a@example.com", providerAccountStableID: "google-sub",
            credentialKind: .oauth, keychainCredentialReference: "test"
        )
        let message = MailMessageEnvelope(
            immutableMessageID: "gmail-3", threadID: "private-thread-123",
            sender: "Recruiting@Example.com", subject: "Interview invitation 98765",
            receivedAt: Date(), bodyText: "Please schedule an interview", links: []
        )
        let candidate = try XCTUnwrap(MailRuleEngine.makeCandidate(message: message, connection: connection, jobs: []))
        XCTAssertNotNil(candidate.sourceThreadHash)
        XCTAssertEqual(candidate.exclusionRuleKeys?.count, 2)
        XCTAssertFalse(candidate.sourceThreadHash?.contains("private-thread") == true)
        XCTAssertFalse(candidate.exclusionRuleKeys?.contains(where: { $0.localizedCaseInsensitiveContains("recruiting") }) == true)
        var sameSender = message
        sameSender.sender = "Hiring Team <recruiting@example.com>"
        sameSender.subject = "Interview invitation 12345"
        XCTAssertEqual(
            candidate.exclusionRuleKeys,
            MailRuleEngine.exclusionRuleKeys(message: sameSender, connection: connection)
        )
    }

    func testPreviouslyConfirmedThreadHasHighestMatchingPriority() throws {
        let connection = MailConnection(
            provider: .microsoft, displayEmail: "a@example.com", providerAccountStableID: "entra-object-id",
            credentialKind: .oauth, keychainCredentialReference: "test"
        )
        let threadID = "conversation-42"
        let threadHash = SourceMessageHasher.scopedHash(
            provider: .microsoft, stableAccountID: connection.providerAccountStableID, kind: "thread", value: threadID
        )
        let jobID = UUID()
        let event = ApplicationEvent(
            applicationID: jobID, eventType: .applied, occurredAt: Date(), stageEffectiveAt: Date(),
            sourceType: .confirmedMail, sourceThreadHash: threadHash
        )
        let matchingJob = Job(id: jobID, companyName: "Different Company", position: "Different Role", salary: "", applicationEvents: [event])
        let competingJob = Job(companyName: "Example", position: "iOS Engineer", salary: "")
        let message = MailMessageEnvelope(
            immutableMessageID: "graph-2", threadID: threadID, sender: "jobs@example.com",
            subject: "Interview invitation", receivedAt: Date(), bodyText: "Interview", links: []
        )
        let candidate = try XCTUnwrap(MailRuleEngine.makeCandidate(message: message, connection: connection, jobs: [competingJob, matchingJob]))
        XCTAssertEqual(candidate.suggestedApplicationID, jobID)
        XCTAssertEqual(candidate.matchConfidence, 0.995)
    }

    @MainActor
    func testExclusionRulesAreDeduplicatedAndScopedToMailboxLineage() throws {
        let connection = MailConnection(
            provider: .gmail, displayEmail: "a@example.com", providerAccountStableID: "google-sub",
            credentialKind: .oauth, keychainCredentialReference: "test"
        )
        let message = MailMessageEnvelope(
            immutableMessageID: "gmail-4", sender: "jobs@example.com", subject: "Online assessment 1234",
            receivedAt: Date(), bodyText: "Complete your online assessment", links: []
        )
        let candidate = try XCTUnwrap(MailRuleEngine.makeCandidate(message: message, connection: connection, jobs: []))
        let rules = MailTrackingManager.addingExclusionRules(for: candidate, to: [])
        XCTAssertEqual(rules.count, 2)
        XCTAssertEqual(MailTrackingManager.addingExclusionRules(for: candidate, to: rules).count, 2)
        XCTAssertTrue(MailTrackingManager.isExcluded(candidate, by: rules))

        var otherLineage = candidate
        otherLineage.sourceLineageID = UUID()
        XCTAssertFalse(MailTrackingManager.isExcluded(otherLineage, by: rules))
    }

    func testReversingMailEventDoesNotOverrideLaterManualStage() {
        let applicationID = UUID()
        let mailStageID = UUID()
        let manualStageID = UUID()
        let mail = ApplicationEvent(
            applicationID: applicationID, eventType: .interview, occurredAt: Date(), stageEffectiveAt: Date(),
            sourceType: .confirmedMail, customStageID: mailStageID
        )
        let manual = ApplicationEvent(
            applicationID: applicationID, eventType: .manualStageSet, occurredAt: Date().addingTimeInterval(1),
            stageEffectiveAt: Date().addingTimeInterval(1), sourceType: .manual, stage: .offer, customStageID: manualStageID
        )
        let reversal = ApplicationEvent(
            applicationID: applicationID, eventType: .note, occurredAt: Date().addingTimeInterval(2),
            sourceType: .manual, reversesEventID: mail.id
        )
        XCTAssertEqual(ApplicationEventReducer.projectedStage(events: [mail, manual, reversal], fallback: .saved), .offer)
        XCTAssertEqual(ApplicationEventReducer.projectedCustomStageID(events: [mail, manual, reversal]), manualStageID)
    }

    func testCustomWorkflowReferencesRoundTrip() throws {
        let workflowID = UUID()
        let stageID = UUID()
        let job = Job(companyName: "Example", position: "Engineer", salary: "", customWorkflowID: workflowID, customStageID: stageID)
        let decoded = try JSONDecoder().decode(Job.self, from: JSONEncoder().encode(job))
        XCTAssertEqual(decoded.customWorkflowID, workflowID)
        XCTAssertEqual(decoded.customStageID, stageID)
    }

    private func makeBundle(info: [String: Any]) throws -> Bundle {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("bundle")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let plist = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try plist.write(to: directory.appendingPathComponent("Info.plist"))
        return try XCTUnwrap(Bundle(url: directory))
    }
}
