import Foundation

@MainActor
final class CustomWorkflowManager: ObservableObject {
    static let shared = CustomWorkflowManager()

    @Published private(set) var workflows: [CustomWorkflow] = []
    @Published private(set) var localReadFailed = false

    private let defaults: UserDefaults
    private let storageKey = "jobpal.customWorkflows.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        reloadFromLocalStorage()
    }

    func reloadFromLocalStorage() {
        guard let data = defaults.data(forKey: storageKey) else {
            workflows = []; localReadFailed = false; return
        }
        do {
            workflows = try JSONDecoder().decode([CustomWorkflow].self, from: data)
            localReadFailed = false
        } catch { localReadFailed = true }
    }

    @discardableResult
    func save(_ workflow: CustomWorkflow) -> Bool {
        guard !localReadFailed else { return false }
        var normalized = workflow
        normalized.name = normalized.name.trimmingCharacters(in: .whitespacesAndNewlines)
        normalized.stages = normalized.stages.enumerated().map { index, stage in
            var value = stage
            value.name = value.name.trimmingCharacters(in: .whitespacesAndNewlines)
            value.order = index
            return value
        }
        normalized.updatedAt = Date()
        guard !normalized.name.isEmpty, !normalized.stages.isEmpty,
              Set(normalized.stages.map(\.id)).count == normalized.stages.count,
              normalized.stages.allSatisfy({ !$0.name.isEmpty }) else { return false }
        var updated = workflows
        if let index = updated.firstIndex(where: { $0.id == normalized.id }) { updated[index] = normalized }
        else { updated.append(normalized) }
        return persist(updated)
    }

    @discardableResult
    func delete(_ workflow: CustomWorkflow) -> Bool {
        guard !localReadFailed else { return false }
        return persist(workflows.filter { $0.id != workflow.id })
    }

    func workflow(id: UUID?) -> CustomWorkflow? {
        guard let id else { return nil }
        return workflows.first { $0.id == id }
    }

    func stage(workflowID: UUID?, stageID: UUID?) -> CustomWorkflowStage? {
        guard let stageID else { return nil }
        return workflow(id: workflowID)?.stages.first { $0.id == stageID }
    }

    private func persist(_ updated: [CustomWorkflow]) -> Bool {
        guard let data = try? JSONEncoder().encode(updated) else { return false }
        defaults.set(data, forKey: storageKey)
        workflows = updated
        return true
    }
}
