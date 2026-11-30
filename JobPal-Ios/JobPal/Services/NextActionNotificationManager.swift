import Foundation
import UserNotifications

enum NextActionNotificationManager {
    static func schedule(_ action: NextAction, company: String, position: String, completion: @escaping ([String]) -> Void) {
        cancel(action.notificationIDs)
        guard action.dueAt != nil, !action.isCompleted, !action.reminderOffsetsSeconds.isEmpty else {
            completion([])
            return
        }
        Task {
            let center = UNUserNotificationCenter.current()
            guard (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) == true else {
                completion([])
                return
            }
            var identifiers: [String] = []
            for request in requests(for: action, company: company, position: position) {
                do {
                    try await center.add(request)
                    identifiers.append(request.identifier)
                } catch {
                    // An unsuccessful system request must never be persisted as scheduled.
                }
            }
            completion(identifiers)
        }
    }

    /// Each scheduling attempt owns its IDs, so a stale callback can cancel only its own requests.
    static func requests(for action: NextAction, company: String, position: String, now: Date = Date()) -> [UNNotificationRequest] {
        guard let dueAt = action.dueAt, !action.isCompleted else { return [] }
        let attempt = UUID().uuidString
        return Set(action.reminderOffsetsSeconds).sorted().compactMap { offset in
            guard offset >= 0 else { return nil }
            let fireDate = dueAt.addingTimeInterval(TimeInterval(-offset))
            guard fireDate > now else { return nil }
            let id = "next-action.\(action.id.uuidString).\(attempt).\(offset)"
            let content = UNMutableNotificationContent()
            content.title = "\(company) · \(position)"
            content.body = action.title
            content.sound = .default
            var calendar = Calendar.current
            calendar.timeZone = TimeZone(identifier: action.timeZoneIdentifier ?? "") ?? .current
            var components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fireDate)
            components.calendar = calendar
            components.timeZone = calendar.timeZone
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        }
    }

    static func cancel(_ identifiers: [String]) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: identifiers)
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: identifiers)
    }
}
