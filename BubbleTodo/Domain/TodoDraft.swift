import Foundation

/// Why a candidate deserves a second look before it is saved.
enum DraftConcern: Hashable, Sendable {
    /// Reported by the model, but the bubble text neither confirms nor contradicts it.
    case unverified
    /// The chat mentions a cancellation or handover that may refer to this item.
    case possiblyCancelled

    var label: String {
        switch self {
        case .unverified: "待核对"
        case .possiblyCancelled: "可能已取消"
        }
    }
}

struct TodoDraft: Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var title: String
    var dueDay: String?
    var dueTimeMinutes: Int?
    var note: String
    var modelVersion: String?
    var concern: DraftConcern?
    var isPreselected = true

    init(
        id: UUID = UUID(),
        title: String,
        dueDay: String? = nil,
        dueTimeMinutes: Int? = nil,
        note: String = "",
        modelVersion: String? = nil
    ) {
        self.id = id
        self.title = title
        self.dueDay = dueDay
        self.dueTimeMinutes = dueDay == nil ? nil : dueTimeMinutes
        self.note = note
        self.modelVersion = modelVersion
    }
}

enum TodoDate {
    static func dayString(from date: Date, calendar: Calendar = .current) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(
            format: "%04d-%02d-%02d",
            components.year ?? 0,
            components.month ?? 0,
            components.day ?? 0
        )
    }

    static func date(from day: String, calendar: Calendar = .current) -> Date? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var components = DateComponents()
        components.calendar = calendar
        components.timeZone = calendar.timeZone
        components.year = parts[0]
        components.month = parts[1]
        components.day = parts[2]
        components.hour = 12
        return calendar.date(from: components)
    }

    static func minutes(from date: Date, calendar: Calendar = .current) -> Int {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    static func timeDate(minutes: Int, calendar: Calendar = .current) -> Date {
        let start = calendar.startOfDay(for: .now)
        return calendar.date(byAdding: .minute, value: minutes, to: start) ?? .now
    }

    static func displayDay(_ day: String, locale: Locale = .autoupdatingCurrent) -> String {
        guard let date = date(from: day) else { return day }
        return date.formatted(
            .dateTime
                .locale(locale)
                .month(.wide)
                .day()
                .weekday(.wide)
        )
    }

    static func compactDay(_ day: String, locale: Locale = .autoupdatingCurrent) -> String {
        guard let date = date(from: day) else { return day }
        return date.formatted(.dateTime.locale(locale).month().day())
    }

    static func displayTime(_ minutes: Int) -> String {
        String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }
}

