import XCTest
@testable import JobPal

@MainActor
final class WorkflowRecoveryTests: XCTestCase {
    private let key = "jobpal.customWorkflows.v1"
    private var domains: [String] = []
    override func tearDown() {
        for domain in domains { UserDefaults(suiteName: domain)?.removePersistentDomain(forName: domain) }
        super.tearDown()
    }
    private func store() -> UserDefaults {
        let domain = "workflow-recovery-" + UUID().uuidString
        domains.append(domain)
        return UserDefaults(suiteName: domain)!
    }
    private func sample() -> CustomWorkflow {
        CustomWorkflow(name: "设计流程", stages: [CustomWorkflowStage(name: "作品集", mappedEventTypes: [.assessment], legacyStatus: .applied, order: 0)])
    }
    func testCorruptBytesCannotBeOverwrittenAndRetryRestoresReadableState() throws {
        let defaults = store(), original = sample()
        let manager = CustomWorkflowManager(defaults: defaults)
        XCTAssertTrue(manager.save(original))
        let saved = try XCTUnwrap(manager.workflows.first)
        let valid = try XCTUnwrap(defaults.data(forKey: key))
        let corrupt = Data("unreadable configuration".utf8)
        defaults.set(corrupt, forKey: key)
        XCTAssertFalse(manager.reloadFromLocalStorage())
        XCTAssertEqual(manager.workflows, [saved])
        XCTAssertFalse(manager.save(sample()))
        XCTAssertFalse(manager.delete(saved))
        XCTAssertEqual(defaults.data(forKey: key), corrupt)
        XCTAssertTrue(CustomWorkflowManager(defaults: defaults).hasReadFailure)
        defaults.set(valid, forKey: key)
        XCTAssertTrue(manager.reloadFromLocalStorage())
        XCTAssertFalse(manager.hasReadFailure)
        XCTAssertNil(manager.actionError)
        XCTAssertEqual(manager.workflows, [saved])
    }
    func testMalformedIdentityAndWrongStorageTypeAreNotAnEmptyWritableStore() throws {
        let defaults = store()
        var workflow = sample(); workflow.stages.append(workflow.stages[0])
        let invalid = try JSONEncoder().encode([workflow])
        defaults.set(invalid, forKey: key)
        let manager = CustomWorkflowManager(defaults: defaults)
        XCTAssertTrue(manager.hasReadFailure)
        XCTAssertFalse(manager.save(sample()))
        XCTAssertEqual(defaults.data(forKey: key), invalid)
        defaults.set("wrong storage type", forKey: key)
        XCTAssertFalse(manager.reloadFromLocalStorage())
        XCTAssertFalse(manager.save(sample()))
        XCTAssertEqual(defaults.string(forKey: key), "wrong storage type")
        defaults.removeObject(forKey: key)
        XCTAssertTrue(manager.reloadFromLocalStorage())
        XCTAssertTrue(manager.workflows.isEmpty)
    }
    func testStaleEditorAndDeleteCannotReplaceAnotherSavedVersion() throws {
        let defaults = store(), manager = CustomWorkflowManager(defaults: store())
        let first = CustomWorkflowManager(defaults: defaults)
        XCTAssertTrue(first.save(sample()))
        let original = try XCTUnwrap(first.workflows.first)
        let other = CustomWorkflowManager(defaults: defaults)
        var changed = original; changed.name = "最新名称"
        XCTAssertTrue(other.save(changed, expected: original))
        let bytes = defaults.data(forKey: key)
        var stale = original; stale.name = "旧草稿"
        XCTAssertFalse(first.save(stale, expected: original))
        XCTAssertFalse(first.delete(original, expected: original))
        XCTAssertEqual(defaults.data(forKey: key), bytes)
        XCTAssertNotNil(first.actionError)
        XCTAssertTrue(manager.workflows.isEmpty, "Independent defaults must remain independent")
    }
    func testNormalizeReorderRestartAndDeletePreserveUnrelatedWorkflows() throws {
        let defaults = store(), manager = CustomWorkflowManager(defaults: store())
        let writer = CustomWorkflowManager(defaults: defaults)
        var value = sample(); value.name = "  流程  "
        value.stages.append(CustomWorkflowStage(name: "  终面  ", mappedEventTypes: [.finalRound], legacyStatus: .interviewing, order: 99))
        value.stages.reverse()
        XCTAssertTrue(writer.save(value))
        let saved = try XCTUnwrap(writer.workflows.first)
        XCTAssertEqual(saved.name, "流程")
        XCTAssertEqual(saved.stages.map(\.order), [0, 1])
        XCTAssertEqual(saved.stages.map(\.name), ["终面", "作品集"])
        let unrelated = sample()
        XCTAssertTrue(writer.save(unrelated))
        let restarted = CustomWorkflowManager(defaults: defaults)
        XCTAssertTrue(restarted.delete(saved))
        XCTAssertEqual(CustomWorkflowManager(defaults: defaults).workflows.map(\.id), [unrelated.id])
        XCTAssertTrue(manager.workflows.isEmpty)
    }
    func testFailedEncodingRetainsOriginalBytesAndPublishedConfiguration() throws {
        let defaults = store(), workflow = sample()
        let manager = CustomWorkflowManager(defaults: defaults)
        XCTAssertTrue(manager.save(workflow))
        let before = manager.workflows, bytes = defaults.data(forKey: key)
        var invalid = sample(); invalid.createdAt = Date(timeIntervalSinceReferenceDate: .infinity)
        XCTAssertFalse(manager.save(invalid))
        XCTAssertEqual(manager.workflows, before)
        XCTAssertEqual(defaults.data(forKey: key), bytes)
        XCTAssertNotNil(manager.actionError)
    }
}
