import Foundation
import UserNotifications

struct NextActionReminderResult {
    let identifiers: [String]
    let warningKey: String?
}

@MainActor
protocol NextActionNotificationClient {
    func authorize() async throws -> Bool
    func add(_ request: UNNotificationRequest) async throws
    func remove(_ identifiers: [String])
}

@MainActor
private struct SystemNextActionNotificationClient: NextActionNotificationClient {
    func authorize() async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
    }
    func add(_ request: UNNotificationRequest) async throws {
        try await UNUserNotificationCenter.current().add(request)
    }
    func remove(_ identifiers: [String]) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }
}

/// A cancelled request can finish after a newer edit. Unique generation IDs keep
/// its cleanup from deleting the newer reminders, and only accepted IDs are saved.
@MainActor
final class NextActionNotificationScheduler {
    private let client: any NextActionNotificationClient
    private var tasks: [UUID: Task<Void, Never>] = [:]
    private var generations: [UUID: UUID] = [:]
    private var scheduledIDs: [UUID: [String]] = [:]

    init(client: any NextActionNotificationClient) { self.client = client }

    func cancel(_ action: NextAction) {
        tasks.removeValue(forKey: action.id)?.cancel()
        generations.removeValue(forKey: action.id)
        client.remove(Array(Set(action.notificationIDs + (scheduledIDs.removeValue(forKey: action.id) ?? []))))
    }

    func schedule(_ action: NextAction, company: String, position: String,
                  completion: @escaping (NextActionReminderResult) -> Void) {
        cancel(action)
        guard let dueAt = action.dueAt, !action.isCompleted, !action.reminderOffsetsSeconds.isEmpty else {
            completion(NextActionReminderResult(identifiers: [], warningKey: nil))
            return
        }
        let offsets = Set(action.reminderOffsetsSeconds.filter { $0 >= 0 }).sorted()
        let dates = offsets.map { ($0, dueAt.addingTimeInterval(TimeInterval(-$0))) }.filter { $0.1 > Date() }
        guard !dates.isEmpty else {
            completion(NextActionReminderResult(identifiers: [], warningKey: "jojo.next.reminder.past"))
            return
        }
        let generation = UUID()
        generations[action.id] = generation
        tasks[action.id] = Task { @MainActor in
            var accepted: [String] = []
            defer {
                if generations[action.id] == generation {
                    generations.removeValue(forKey: action.id)
                    tasks.removeValue(forKey: action.id)
                }
            }
            do {
                let authorized = try await client.authorize()
                guard !Task.isCancelled, generations[action.id] == generation else { return }
                guard authorized else {
                    completion(NextActionReminderResult(identifiers: [], warningKey: "jojo.next.reminder.denied"))
                    return
                }
                var failed = false
                var expired = dates.count < offsets.count
                for (offset, fireDate) in dates {
                    guard !Task.isCancelled, generations[action.id] == generation else { client.remove(accepted); return }
                    guard fireDate > Date() else { expired = true; continue }
                    let id = "next-action.\(action.id.uuidString).\(generation.uuidString).\(offset)"
                    let content = UNMutableNotificationContent()
                    content.title = "\(company) · \(position)"
                    content.body = action.title
                    content.sound = .default
                    let zone = TimeZone(identifier: action.timeZoneIdentifier ?? "") ?? .current
                    let components = Calendar.current.dateComponents(in: zone, from: fireDate)
                    let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                    do {
                        try await client.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
                        accepted.append(id)
                    } catch { failed = true }
                    guard !Task.isCancelled, generations[action.id] == generation else { client.remove(accepted); return }
                }
                scheduledIDs[action.id] = accepted
                completion(NextActionReminderResult(identifiers: accepted, warningKey: failed ? "jojo.next.reminder.failed" : (expired ? "jojo.next.reminder.past" : nil)))
            } catch {
                guard !Task.isCancelled, generations[action.id] == generation else { client.remove(accepted); return }
                completion(NextActionReminderResult(identifiers: accepted, warningKey: "jojo.next.reminder.failed"))
            }
        }
    }
}

enum NextActionNotificationManager {
    @MainActor private static let scheduler = NextActionNotificationScheduler(client: SystemNextActionNotificationClient())
    static func schedule(_ action: NextAction, company: String, position: String, completion: @escaping (NextActionReminderResult) -> Void) {
        DispatchQueue.main.async { scheduler.schedule(action, company: company, position: position, completion: completion) }
    }
    static func cancel(_ action: NextAction) {
        DispatchQueue.main.async { scheduler.cancel(action) }
    }
}
