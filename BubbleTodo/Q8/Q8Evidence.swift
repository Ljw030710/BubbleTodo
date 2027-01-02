import Foundation
import Vision

struct Q8Line: Sendable, Decodable {
    let text: String
    let green: Double
    let confidence: Double
}

struct Q8Frame: Sendable {
    let width: Int
    let height: Int
    var pixels: [UInt8]
    var lines = [Q8Line]()
    var ocrAvailable = true
    var cancellations = [String]()

    init(_ image: CGImage) throws {
        guard image.width > 0, image.height > 0 else { throw Q8Error.image }
        let scale = min(1.0, 4096.0 / Double(max(image.width, image.height)),
                        sqrt(6_000_000 / (Double(image.width) * Double(image.height))))
        let w = max(1, Int(Double(image.width) * scale))
        let h = max(1, Int(Double(image.height) * scale))
        width = w
        height = h
        pixels = [UInt8](repeating: 0, count: w*h*4)
        let rendered = try pixels.withUnsafeMutableBytes { raw -> CGImage in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8,
                bytesPerRow: 4*w, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw Q8Error.image }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            guard let result = ctx.makeImage() else { throw Q8Error.image }
            return result
        }
        try Task.checkCancellation()
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["zh-Hans", "en-US"]
        request.usesLanguageCorrection = true
        do {
            try VNImageRequestHandler(cgImage: rendered, orientation: .up).perform([request])
        } catch {
            ocrAvailable = false
            return
        }
        for obs in (request.results ?? []).sorted(by: { $0.boundingBox.midY > $1.boundingBox.midY }) {
            guard let text = obs.topCandidates(1).first else { continue }
            if Q8Evidence.mentionsCancellation(text.string) { cancellations.append(text.string) }
            let box = obs.boundingBox
            let x0 = max(0,Int(box.minX * Double(w))), x1 = min(w,Int(box.maxX * Double(w)))
            let y0 = max(0,Int((1 - box.maxY) * Double(h))), y1 = min(h,Int((1 - box.minY) * Double(h)))
            var green = 0, total = 0
            for y in stride(from: y0, to: y1, by: 2) {
                for x in stride(from: x0, to: x1, by: 2) {
                    let i = 4*(w*y+x)
                    let r = Int(pixels[i]), g = Int(pixels[i+1]), b = Int(pixels[i+2])
                    if g > 130 && g-r > 38 && g-b > 30 { green += 1 }
                    total += 1
                }
            }
            let ratio = Double(green) / Double(max(total, 1))
            if ratio > 0.24 {
                lines.append(Q8Line(text: text.string, green: ratio, confidence: Double(text.confidence)))
            }
        }
    }
}

private extension String {
    func matchesQ8(_ pattern: String) -> Bool { range(of: pattern, options: .regularExpression) != nil }
    func trimQ8(_ chars: String) -> String { trimmingCharacters(in: CharacterSet(charactersIn: chars)) }
    func dropQ8(_ pattern: String) -> String {
        replacingOccurrences(of: pattern, with: "", options: .regularExpression)
    }
}

enum Q8Evidence {
    private static let hour = #"(?:[01]?\d|2[0-3]):[0-5]\d"#
    private static let verb = "归还|拿回|送还|送回|还回|取回|交还|取走|提交|上交|递交|寄出|邮寄|领取|取件|购买|更换|送去|带去|买|缴纳|支付|参加|接送|收取|打印|签收|检查|维修|安装|整理|预约|交接|收拾|送交|搬运|修理"
    private static let negative = "取消|不用(?:我)?去|不去了|不用再去|不用办|不必|不用我|不用了|是你去|另有人去|交给你|我不去|作废|不需要|撤销"
    private static let unsure = "不取消|别取消|不用取消|没取消|要不要|是否|再看看|待定|还没|大概|如果|也许|可能|暂时|好像|尽量|再商量|能否|可不可以|可以吗|[?？]|已经完成|已经办好|已收到"
    private static let changed = "改到|改成|调整到|推迟到|挪到|提前到|延到|改为"

    private static let dropped = "取消|不用|不去|作废|撤销|改由|换人|别去|已经办"
    // Courtesies and negated cancellations. The lookbehinds keep questions such as
    // “要不取消吧” and “能不能取消” as warnings.
    private static let harmless = "不用(?:谢|客气|担心|着急|急)|(?<!要)(?:不|别|没|没有)取消|(?<![要能会用])不[要能会用]取消|不必取消"

    /// What the green bubbles prove, and what they mention without a full date and time.
    struct Proof {
        let drafts: [TodoDraft]
        /// Titles cancelled in the text, or whole lines that hand an item to someone else.
        let removed: Set<String>
        let untimed: [String]
    }

    static func mentionsCancellation(_ text: String) -> Bool {
        text.precomposedStringWithCompatibilityMapping.dropQ8(#"\s+"#).dropQ8(harmless).matchesQ8(dropped)
    }

    /// Length of the longest run shared by an item's object and `text`, ignoring the leading
    /// verb so that “提交报告” and “提交材料” are unrelated. Runs under two characters are noise.
    static func overlap(_ title: String, _ text: String) -> Int {
        let object = title.dropQ8("^(?:" + verb + ")")
        let a = Array(object.count < 2 ? title : object)
        let b = Array(text.precomposedStringWithCompatibilityMapping.dropQ8(#"\s+"#))
        var best = 0
        var previous = [Int](repeating: 0, count: b.count + 1)
        for x in a {
            var row = [Int](repeating: 0, count: b.count + 1)
            for (j, y) in b.enumerated() where x == y {
                row[j + 1] = previous[j] + 1
                best = max(best, row[j + 1])
            }
            previous = row
        }
        return best < 2 ? 0 : best
    }

    /// Model items the proof does not cover. They stay visible instead of vanishing:
    /// selected when a green bubble mentions them, otherwise left for the user to pick.
    static func unverified(_ raw: [TodoDraft], against proof: Proof) -> [TodoDraft] {
        let known = proof.drafts.map(\.title) + proof.removed
        return raw.compactMap { item in
            let explained = known.map { overlap(item.title, $0) }.max() ?? 0
            let mentioned = proof.untimed.map { overlap(item.title, $0) }.max() ?? 0
            let sameSlot = proof.drafts.contains {
                $0.dueDay == item.dueDay && $0.dueTimeMinutes == item.dueTimeMinutes
            }
            guard mentioned > explained || (explained == 0 && !sameSlot) else { return nil }
            var kept = item
            kept.concern = .unverified
            kept.isPreselected = mentioned > explained
            return kept
        }
    }

    /// Unselects only the items a cancellation names. If a cancellation cannot be tied to any
    /// item (“那个不用去了”), every item is left for the user to pick.
    static func flagCancelled(_ drafts: [TodoDraft], by lines: [String], removed: Set<String>) -> [TodoDraft] {
        var flagged = Set<UUID>()
        for line in lines {
            let named = drafts.filter { overlap($0.title, line) > 0 }
            if named.isEmpty && removed.contains(where: { overlap($0, line) > 0 }) { continue }
            flagged.formUnion((named.isEmpty ? drafts : named).map(\.id))
        }
        return drafts.map { draft in
            guard flagged.contains(draft.id) else { return draft }
            var draft = draft
            draft.concern = .possiblyCancelled
            draft.isPreselected = false
            return draft
        }
    }

    static func collect(_ lines: [Q8Line], clock: Q8Clock) -> Proof? {
        let calendar = clock.calendar
        guard let anchor = clock.anchor, calendar.isDate(anchor, inSameDayAs: clock.captured),
              let pattern = try? NSRegularExpression(pattern: #"(今天|明天|后天|\d{1,2}月\d{1,2}[日号])("# + hour + #")(?!\d)"#),
              let hm = try? NSRegularExpression(pattern: hour) else { return nil }
        var found = false
        var plan = [String: TodoDraft]()
        var removed = Set<String>()
        var untimed = [String]()
        for line in lines {
            let s = line.text.precomposedStringWithCompatibilityMapping.dropQ8(#"\s+"#).trimQ8("。,!;")
            if s.isEmpty { continue }
            if s.matchesQ8("他明天|她明天|让你|你明天|你今天|你后天|由你|由他|由她|你负责|他负责|她负责|暂定|已办完|已经做好")
                || s.matchesQ8(unsure) || line.green < 0.34 { return nil }
            if line.confidence < 0.75 {
                if s.matchesQ8("^(?:嗯,?|好的?,?|行,?)?(?:我)?(?:记下了|先忙去了|先这样|知道了|回见|收到|回头聊|谢谢)?$") { continue }
                // A low-confidence calendar preamble cannot invalidate later explicit commitments.
                // Keep the stricter threshold for any action, clock, cancellation or update.
                if !found && s.matchesQ8("^(?:我)?(?:先|刚好|正好)?(?:在|正在)?(?:排时间|看(?:看|一下)?日历|翻(?:翻|一下)?日历)$") { continue }
                return nil
            }
            if s.matchesQ8(negative) {
                if s.matchesQ8(#"\d[:点]"#) { return nil }
                let names = plan.keys.filter { s.contains($0) }
                if names.count > 1 { return nil }
                if let name = names.first {
                    plan[name] = nil
                    removed.insert(name)
                }
                else if s.matchesQ8("是你去|交给你|不归我") { removed.insert(s) }
                else { return nil }
                continue
            }
            let range = NSRange(s.startIndex..., in: s)
            guard let match = pattern.firstMatch(in: s, range: range) else {
                if s.matchesQ8(hour + "|[一二三四五六七八九十0-9]点|改到|改成|挪到|改为|另约") { return nil }
                untimed.append(s)
                continue
            }
            let ns = s as NSString
            guard hm.numberOfMatches(in: s, range: range) == 1,
                  let title = action(ns.substring(to: match.range.location), ns.substring(from: NSMaxRange(match.range))),
                  let date = resolve(ns.substring(with: match.range(at: 1)), anchor: anchor, calendar: calendar)
            else { return nil }
            let time = ns.substring(with: match.range(at: 2)).split(separator: ":").compactMap { Int($0) }
            guard time.count == 2 else { return nil }
            let day = TodoDate.dayString(from: date, calendar: calendar)
            let minute = time[0]*60 + time[1]
            if s.matchesQ8(changed) {
                if plan[title] == nil { return nil }
            } else if let old = plan[title], old.dueDay != day || old.dueTimeMinutes != minute { return nil }
            plan[title] = TodoDraft(title: title, dueDay: day, dueTimeMinutes: minute)
            removed.remove(title)
            found = true
        }
        guard found, plan.count <= 3 else { return nil }
        let drafts = plan.values.sorted {
            ($0.dueDay ?? "", $0.dueTimeMinutes ?? 0, $0.title) < ($1.dueDay ?? "", $1.dueTimeMinutes ?? 0, $1.title)
        }
        return Proof(drafts: drafts, removed: removed, untimed: untimed)
    }

    private static func action(_ left: String, _ right: String) -> String? {
        let before = left.trimQ8("，,。")
            .dropQ8("(?:我)?(?:就)?(?:选|选在|安排在|排在|放在|定在|决定在|改到|改成|改为|调整到|推迟到|挪到|提前到|延到)$")
            .dropQ8(",+$").dropQ8("(?:这件事|这事|的话)$").dropQ8("^(?:那)?我(?:把|来|去)?")
        let after = right.trimQ8(",。").dropQ8("^(?:轮到)?(?:由)?(?:我|我来)?(?:去)?").dropQ8("了$")
        let keep = [before,after].filter { $0.matchesQ8("^(?:" + verb + ")[一-鿿A-Za-z0-9]{2,15}$") }
        guard keep.count == 1, let title = keep.first,
              !title.matchesQ8("然后|但是|以及|再去|不用|之前|以后|回来|了吗|已经|完了|那天|同时") else { return nil }
        if title == after && !before.isEmpty && !before.matchesQ8("^(?:那|改了|刚改了|时间改了|时间变了)?(?:,?我)?$") { return nil }
        if title == before && !["", "去", "去办", "过去", "办"].contains(after) { return nil }
        return title
    }

    private static func resolve(_ word: String, anchor: Date, calendar: Calendar) -> Date? {
        if let days = ["今天","明天","后天"].firstIndex(of: word) {
            return calendar.date(byAdding: .day, value: days, to: anchor)
        }
        let parts = word.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        guard parts.count == 2 else { return nil }
        let c = DateComponents(year: calendar.component(.year, from: anchor), month: parts[0], day: parts[1])
        guard let date = calendar.date(from: c), calendar.component(.month, from: date) == parts[0],
              calendar.component(.day, from: date) == parts[1],
              let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: anchor), to: date).day,
              abs(days) <= 31 else { return nil }
        return date
    }
}
