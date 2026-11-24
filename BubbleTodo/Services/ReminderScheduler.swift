import Foundation
import UserNotifications

enum ReminderScheduler {
    static let leadMinutesStorageKey = "reminderLeadMinutes"
    static let defaultLeadMinutes = 15
    static let supportedLeadMinutes = [0, 5, 15, 30]

    struct PlannedNotification: Equatable, Sendable {
        let fireComponents: DateComponents
        let body: String
    }

    static var currentLeadMinutes: Int {
        guard let stored = UserDefaults.standard.object(forKey: leadMinutesStorageKey) as? Int else {
            return defaultLeadMinutes
        }
        return max(0, stored)
    }

    static func plannedNotification(
        dueDay: String?,
        dueTimeMinutes: Int?,
        isCompleted: Bool,
        leadMinutes: Int = defaultLeadMinutes,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> PlannedNotification? {
        guard !isCompleted,
              let dueDay,
              let baseDate = TodoDate.date(from: dueDay, calendar: calendar) else {
            return nil
        }

        let startOfDay = calendar.startOfDay(for: baseDate)
        let clampedLead = max(0, leadMinutes)
        let fireDate: Date
        let body: String

        if let dueTimeMinutes {
            guard let dueDate = calendar.date(byAdding: .minute, value: dueTimeMinutes, to: startOfDay),
                  let leadDate = calendar.date(byAdding: .minute, value: -clampedLead, to: dueDate) else {
                return nil
            }

            if leadDate > now {
                fireDate = leadDate
                body = clampedLead > 0
                    ? "\(TodoDate.displayTime(dueTimeMinutes)) 到期（提前 \(clampedLead) 分钟）"
                    : "\(TodoDate.displayTime(dueTimeMinutes)) 到期"
            } else if dueDate > now {
                fireDate = dueDate
                body = "\(TodoDate.displayTime(dueTimeMinutes)) 到期"
            } else {
                return nil
            }
        } else {
            guard let morningDate = calendar.date(byAdding: .hour, value: 9, to: startOfDay),
                  morningDate > now else {
                return nil
            }
            fireDate = morningDate
            body = "今天待办"
        }

        let components = calendar.dateComponents(
            [.year, .month, .day, .hour, .minute],
            from: fireDate
        )
        return PlannedNotification(fireComponents: components, body: body)
    }

    static func requestAuthorizationIfNeeded() async -> Bool {
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || ProcessInfo.processInfo.arguments.contains("-disable-notification-prompt") {
            return false
        }

        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        case .authorized, .provisional, .ephemeral:
            return true
        case .denied:
            return false
        @unknown default:
            return false
        }
    }

    @MainActor
    static func sync(_ item: TodoItem, leadMinutes: Int = currentLeadMinutes) {
        let id = item.id.uuidString
        let title = item.title
        let dueDay = item.dueDay
        let dueTimeMinutes = item.dueTimeMinutes
        let isCompleted = item.isCompleted

        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])

        guard let plan = plannedNotification(
            dueDay: dueDay,
            dueTimeMinutes: dueTimeMinutes,
            isCompleted: isCompleted,
            leadMinutes: leadMinutes
        ) else {
            return
        }

        Task {
            guard await requestAuthorizationIfNeeded() else { return }

            let content = UNMutableNotificationContent()
            content.title = title
            content.body = plan.body
            content.sound = .default

            let trigger = UNCalendarNotificationTrigger(
                dateMatching: plan.fireComponents,
                repeats: false
            )
            let request = UNNotificationRequest(
                identifier: id,
                content: content,
                trigger: trigger
            )
            try? await center.add(request)
        }
    }

    @MainActor
    static func rescheduleAll(_ items: [TodoItem], leadMinutes: Int = currentLeadMinutes) {
        for item in items {
            sync(item, leadMinutes: leadMinutes)
        }
    }

    static func cancel(ids: [UUID]) {
        guard !ids.isEmpty else { return }
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: ids.map(\.uuidString)
        )
    }

    static func cancelAll() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }
}
