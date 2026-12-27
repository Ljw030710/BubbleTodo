// App-independent verification helper. Call after strict schema validation.
import Foundation

enum CaptureExpiry {
    enum Failure: Error { case invalidClock, invalidItem, untrustedDate }

    static func parseInstant(_ text: String) throws -> Date {
        let formatter = ISO8601DateFormatter()
        if let value = formatter.date(from: text) { return value }
        formatter.formatOptions.insert(.withFractionalSeconds)
        guard let value = formatter.date(from: text) else { throw Failure.invalidClock }
        return value
    }

    /// Preserve the original item dictionaries, including any explicit nulls.
    /// A date without an hour lasts the entire day in the event time zone.
    static func filter(_ data: Data, importedAt: Date, zone: TimeZone, reliable: Bool) throws -> Data {
        guard let value = try JSONSerialization.jsonObject(with: data) as? [String:Any],
              value.count == 1, let items = value["items"] as? [[String:Any]],
              items.count <= 8 else { throw Failure.invalidItem }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.calendar = calendar
        parser.timeZone = zone
        parser.isLenient = false
        let remaining = try items.filter { item in
            guard Set(item.keys) == ["date","time","title","note"] else { throw Failure.invalidItem }
            if item["date"] is NSNull {
                guard item["time"] is NSNull else { throw Failure.invalidItem }
                return true
            }
            guard reliable else { throw Failure.untrustedDate }
            guard let date = item["date"] as? String else { throw Failure.invalidItem }
            let hasTime = !(item["time"] is NSNull)
            if hasTime && !(item["time"] is String) { throw Failure.invalidItem }
            let text = hasTime ? date + " " + (item["time"] as? String ?? "") : date
            parser.dateFormat = hasTime ? "yyyy-MM-dd HH:mm" : "yyyy-MM-dd"
            guard let due = parser.date(from: text), parser.string(from: due) == text else {
                throw Failure.invalidClock
            }
            if hasTime { return due >= importedAt }
            return calendar.compare(due, to: importedAt, toGranularity: .day) != .orderedAscending
        }
        return try JSONSerialization.data(withJSONObject: ["items":remaining],options: [.sortedKeys])
    }
}
