import Foundation
import ImageIO

struct Q8Clock: Sendable {
    let anchor: Date?
    let captured: Date
    let imported: Date
    let zone: TimeZone
    var source: AnchorSource = .userConfirmed

    var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = zone
        return c
    }

    static func photoTime(in data: Data, now: Date = .now) -> Date? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any],
              let exif = props[kCGImagePropertyExifDictionary as String] as? [String: Any],
              let value = exif[kCGImagePropertyExifDateTimeOriginal as String] as? String else { return nil }
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.timeZone = .current
        let offset = exif["OffsetTimeOriginal"] as? String ?? ""
        parser.dateFormat = "yyyy:MM:dd HH:mm:ss" + (offset.isEmpty ? "" : "XXXXX")
        guard let date = parser.date(from: value + offset), date <= now else { return nil }
        return date
    }

    func prompt(group: Bool) throws -> String {
        guard captured <= imported, anchor.map({ $0 <= captured }) ?? true else { throw Q8Error.clock }
        let fmt = ISO8601DateFormatter()
        fmt.timeZone = zone
        let now = anchor == nil ? imported : captured
        let stamp = fmt.string(from: now)
        let fields: [String: Any] = [
            "anchor_reliable": anchor != nil,
            "anchor_source": anchor == nil ? "import_fallback" : source.rawValue,
            "captured_at": anchor == nil ? NSNull() as Any : stamp,
            "conversation_anchor_datetime": anchor.map { fmt.string(from: $0) as Any } ?? NSNull(),
            "imported_at": stamp,
            "timezone": zone.identifier
        ]
        let data = try JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys, .withoutEscapingSlashes])
        let heading = anchor.map { calendar.isDate($0, inSameDayAs: now) } == true
            ? "截图对应的当前日期是 " : "导入时的当前日期是 "
        let instruction = group ? """
        请读取这张微信群聊截图，只提取右侧绿色气泡用户明确参与、接受或负责的最终日程。
        其他成员的白色气泡只能用于理解上下文，不能单独给绿色用户新增事项。
        忽略仍在讨论、绿色用户未确认、已拒绝、已取消或已被替代的安排。
        """ : """
        请读取这张微信私聊截图，只提取右侧绿色气泡中明确提出、确认或提醒的最终日程。
        左侧白色气泡只能用于理解上下文，不能单独产生事项。忽略已取消或已被替代的安排。
        """
        return """
        \(heading)\(TodoDate.dayString(from: now, calendar: calendar))。
        时间信息 \(String(decoding: data, as: UTF8.self))
        按每条发言当日理解“今天、明天、下周”，跨午夜时分开算。以 imported_at 判断是否过期，截图顶栏仅为拍摄时钟。只保留本人最终仍需执行的事项，已完成、已取消、被替代或已过期的跳过。只有日期时保留当天，time 填 null。无可靠日期时 date 和 time 都填 null，把无法换算的时间原话保留在 note。不得按导入日猜测聊天日。
        \(instruction)
        仅输出合法 JSON，格式固定为 {"items":[{"title":"事项标题","date":"YYYY-MM-DD","time":"HH:MM","note":"补充提醒"}]}。
        没有符合条件的日程时输出 {"items":[]}，不要输出解释或 Markdown。
        """
    }
}
