import Foundation

struct TodoTimelineSection: Identifiable {
    let id: String
    let title: String
    let items: [TodoItem]

    static func build(
        from allItems: [TodoItem],
        now: Date = .now,
        calendar: Calendar = .current,
        showCompleted: Bool
    ) -> [TodoTimelineSection] {
        let startOfToday = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: startOfToday) ?? startOfToday
        var overdue: [TodoItem] = []
        var today: [TodoItem] = []
        var tomorrowItems: [TodoItem] = []
        var future: [String: [TodoItem]] = [:]
        var unscheduled: [TodoItem] = []
        var completed: [TodoItem] = []

        for item in allItems {
            if item.isCompleted {
                completed.append(item)
                continue
            }

            guard let day = item.dueDay, let date = TodoDate.date(from: day, calendar: calendar) else {
                unscheduled.append(item)
                continue
            }

            let dueStart = calendar.startOfDay(for: date)
            if dueStart < startOfToday {
                overdue.append(item)
            } else if calendar.isDate(dueStart, inSameDayAs: startOfToday) {
                if let minutes = item.dueTimeMinutes,
                   let dueTime = calendar.date(byAdding: .minute, value: minutes, to: startOfToday),
                   dueTime < now {
                    overdue.append(item)
                } else {
                    today.append(item)
                }
            } else if calendar.isDate(dueStart, inSameDayAs: tomorrow) {
                tomorrowItems.append(item)
            } else {
                future[day, default: []].append(item)
            }
        }

        var sections: [TodoTimelineSection] = []
        append(title: "已逾期", id: "overdue", items: overdue, to: &sections)
        append(title: "今天", id: "today", items: today, to: &sections)
        append(
            title: "明天 · \(compactDay(tomorrow, calendar: calendar))",
            id: "tomorrow",
            items: tomorrowItems,
            to: &sections
        )

        for day in future.keys.sorted() {
            append(
                title: TodoDate.date(from: day, calendar: calendar)
                    .map { compactDay($0, calendar: calendar) } ?? day,
                id: "day-\(day)",
                items: future[day] ?? [],
                to: &sections
            )
        }

        append(title: "待安排", id: "unscheduled", items: unscheduled, to: &sections)

        if showCompleted {
            let sortedCompleted = completed.sorted {
                ($0.completedAt ?? $0.updatedAt) > ($1.completedAt ?? $1.updatedAt)
            }
            if !sortedCompleted.isEmpty {
                sections.append(.init(id: "completed", title: "已完成", items: sortedCompleted))
            }
        }

        return sections
    }

    private static func append(
        title: String,
        id: String,
        items: [TodoItem],
        to sections: inout [TodoTimelineSection]
    ) {
        guard !items.isEmpty else { return }
        sections.append(.init(id: id, title: title, items: items.sorted(by: sortItems)))
    }

    private static func sortItems(_ lhs: TodoItem, _ rhs: TodoItem) -> Bool {
        // The overdue section spans several days; "yyyy-MM-dd" sorts chronologically.
        if let left = lhs.dueDay, let right = rhs.dueDay, left != right { return left < right }
        switch (lhs.dueTimeMinutes, rhs.dueTimeMinutes) {
        case let (left?, right?):
            if left != right { return left < right }
        case (_?, nil):
            return true
        case (nil, _?):
            return false
        case (nil, nil):
            break
        }
        return lhs.createdAt < rhs.createdAt
    }

    private static func compactDay(_ date: Date, calendar: Calendar) -> String {
        let components = calendar.dateComponents([.month, .day], from: date)
        return "\(components.month ?? 0)月\(components.day ?? 0)日"
    }
}
