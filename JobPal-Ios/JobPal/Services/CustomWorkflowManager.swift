import Foundation

@MainActor
final class CustomWorkflowManager: ObservableObject {
    static let shared = CustomWorkflowManager()

    @Published private(set) var workflows: [CustomWorkflow] = []
    @Published private(set) var hasReadFailure = false
    @Published private(set) var actionError: String?

    private let defaults: UserDefaults
    private let storageKey = "jobpal.customWorkflows.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        reloadFromLocalStorage()
    }

    @discardableResult
    func reloadFromLocalStorage() -> Bool {
        do {
            if defaults.object(forKey: storageKey) != nil, defaults.data(forKey: storageKey) == nil {
                throw CocoaError(.coderReadCorrupt)
            }
            let decoded = try defaults.data(forKey: storageKey).map { try JSONDecoder().decode([CustomWorkflow].self, from: $0) } ?? []
            guard Set(decoded.map(\.id)).count == decoded.count, decoded.allSatisfy(Self.isValid) else {
                throw CocoaError(.coderReadCorrupt)
            }
            workflows = decoded
            hasReadFailure = false
            actionError = nil
            return true
        } catch {
            // Preserve the last readable configuration and the original bytes.
            hasReadFailure = true
            actionError = "workflow.error.read".localized
            return false
        }
    }

    func dismissError() { actionError = nil }

    @discardableResult
    func save(_ workflow: CustomWorkflow, expected: CustomWorkflow? = nil) -> Bool {
        guard reloadFromLocalStorage() else { return false }
        if let expected, self.workflow(id: expected.id) != expected {
            actionError = "workflow.error.changed".localized
            return false
        }
        var normalized = workflow
        normalized.name = normalized.name.trimmingCharacters(in: .whitespacesAndNewlines)
        normalized.stages = normalized.stages.enumerated().map { index, stage in
            var value = stage
            value.name = value.name.trimmingCharacters(in: .whitespacesAndNewlines)
            value.order = index
            return value
        }
        normalized.updatedAt = Date()
        guard Self.isValid(normalized) else {
            actionError = "workflow.error.invalid".localized
            return false
        }

        var next = workflows
        if let index = next.firstIndex(where: { $0.id == normalized.id }) {
            next[index] = normalized
        } else {
            next.append(normalized)
        }
        return persist(next)
    }

    @discardableResult
    func delete(_ workflow: CustomWorkflow, expected: CustomWorkflow? = nil) -> Bool {
        guard reloadFromLocalStorage() else { return false }
        if let expected, self.workflow(id: expected.id) != expected {
            actionError = "workflow.error.changed".localized
            return false
        }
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

    private static func isValid(_ value: CustomWorkflow) -> Bool {
        !value.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !value.stages.isEmpty &&
        Set(value.stages.map(\.id)).count == value.stages.count &&
        value.stages.allSatisfy { !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    private func persist(_ next: [CustomWorkflow]) -> Bool {
        do {
            let data = try JSONEncoder().encode(next)
            defaults.set(data, forKey: storageKey)
            workflows = next
            actionError = nil
            return true
        } catch {
            actionError = "workflow.error.save".localized
            return false
        }
    }
}
