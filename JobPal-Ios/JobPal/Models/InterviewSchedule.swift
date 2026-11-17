import Foundation

/// 将日期与时分合并为同一条日程，持久化时不再误用表单打开的时刻。
enum InterviewSchedule {
    static func interval(on day: Date, start: Date, end: Date, calendar: Calendar = .current) -> DateInterval? {
        guard let startDate = combine(day, time: start, calendar: calendar),
              let endDate = combine(day, time: end, calendar: calendar), endDate > startDate else { return nil }
        return DateInterval(start: startDate, end: endDate)
    }

    static func time(_ value: String, on day: Date, calendar: Calendar = .current) -> Date? {
        let parts = value.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
              (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)
    }

    static func string(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    private static func combine(_ day: Date, time: Date, calendar: Calendar) -> Date? {
        let parts = calendar.dateComponents([.hour, .minute], from: time)
        return calendar.date(bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0, second: 0, of: day)
    }
}
