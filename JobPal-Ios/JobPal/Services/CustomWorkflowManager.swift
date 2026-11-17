import Foundation

@MainActor
final class CustomWorkflowManager: ObservableObject {
    static let shared = CustomWorkflowManager()

    @Published private(set) var workflows: [CustomWorkflow] = []

    private let defaults: UserDefaults
    private let storageKey = "jobpal.customWorkflows.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        reloadFromLocalStorage()
    }

    func reloadFromLocalStorage() {
        if let data = defaults.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([CustomWorkflow].self, from: data) {
            workflows = decoded
        }
    }

    func save(_ workflow: CustomWorkflow) {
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
              normalized.stages.allSatisfy({ !$0.name.isEmpty }) else { return }

        if let index = workflows.firstIndex(where: { $0.id == normalized.id }) {
            workflows[index] = normalized
        } else {
            workflows.append(normalized)
        }
        persist()
    }

    func delete(_ workflow: CustomWorkflow) {
        workflows.removeAll { $0.id == workflow.id }
        persist()
    }

    func workflow(id: UUID?) -> CustomWorkflow? {
        guard let id else { return nil }
        return workflows.first { $0.id == id }
    }

    func stage(workflowID: UUID?, stageID: UUID?) -> CustomWorkflowStage? {
        guard let stageID else { return nil }
        return workflow(id: workflowID)?.stages.first { $0.id == stageID }
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(workflows) else { return }
        defaults.set(data, forKey: storageKey)
    }
}
