import Foundation
import UserNotifications

enum NextActionNotificationManager {
    static func schedule(_ action: NextAction, company: String, position: String, completion: @escaping ([String]) -> Void) {
        guard let dueAt = action.dueAt, !action.isCompleted, !action.reminderOffsetsSeconds.isEmpty else {
            cancel(action.notificationIDs)
            completion([])
            return
        }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            guard granted else { completion([]); return }
            let center = UNUserNotificationCenter.current()
            center.removePendingNotificationRequests(withIdentifiers: action.notificationIDs)
            var identifiers: [String] = []
            for offset in action.reminderOffsetsSeconds where offset >= 0 {
                let fireDate = dueAt.addingTimeInterval(TimeInterval(-offset))
                guard fireDate > Date() else { continue }
                let id = "next-action.\(action.id.uuidString).\(offset)"
                let content = UNMutableNotificationContent()
                content.title = "\(company) · \(position)"
                content.body = action.title
                content.sound = .default
                let components = Calendar.current.dateComponents(in: TimeZone(identifier: action.timeZoneIdentifier ?? "") ?? .current, from: fireDate)
                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
                center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
                identifiers.append(id)
            }
            completion(identifiers)
        }
    }

    static func cancel(_ identifiers: [String]) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: identifiers)
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: identifiers)
    }
}
