import Foundation
import UserNotifications

/// Tells you about a deadline a week before, a day before and on the day, at 9 in the morning.
enum Reminders {
    static let daysBefore = [7, 1, 0]

    static func dates(for deadline: Date, now: Date = Date(), calendar: Calendar = .current) -> [(days: Int, date: Date)] {
        daysBefore.compactMap { days in
            guard let day = calendar.date(byAdding: .day, value: -days, to: deadline),
                  let date = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day),
                  date > now else { return nil }
            return (days, date)
        }
    }

    private static func identifiers(_ item: Case) -> [String] { daysBefore.map { "\(item.id) \($0)" } }

    /// The newest request for each case. The permission question can stay open while the
    /// deadline is changed or removed, and only the last choice may set reminders.
    private static let lock = NSLock()
    private nonisolated(unsafe) static var newest: [UUID: UUID] = [:]

    static func begin(_ id: UUID) -> UUID {
        let request = UUID()
        lock.withLock { newest[id] = request }
        return request
    }

    static func isNewest(_ request: UUID, for id: UUID) -> Bool { lock.withLock { newest[id] == request } }

    static func cancel(_ item: Case) {
        _ = begin(item.id)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: identifiers(item))
    }

    static func schedule(_ item: Case) {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        cancel(item)
        guard let deadline = item.deadline, !item.isClosed else { return }
        let request = begin(item.id)
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { allowed, _ in
            guard allowed, isNewest(request, for: item.id) else { return }
            for (days, date) in dates(for: deadline) {
                let content = UNMutableNotificationContent()
                content.title = item.shownTitle
                content.body = days == 0 ? "The deadline is today." : days == 1 ? "The deadline is tomorrow."
                    : "The deadline is in \(days) days."
                content.sound = .default
                let when = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
                center.add(UNNotificationRequest(identifier: "\(item.id) \(days)", content: content,
                                                 trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
            }
        }
    }
}
