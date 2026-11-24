import Foundation

struct ChineseDateParser: Sendable {
    let now: Date
    let calendar: Calendar

    struct Result: Equatable, Sendable {
        let day: String?
        let minutes: Int?
        let cleaned: String
    }

    init(now: Date = .now, calendar: Calendar = .current) {
        self.now = now
        self.calendar = calendar
    }

    func parse(_ text: String) -> Result {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return Result(day: nil, minutes: nil, cleaned: trimmed)
        }

        let dateMatch = matchDate(in: trimmed)
        guard let resolvedDate = dateMatch?.date else {
            return Result(day: nil, minutes: nil, cleaned: trimmed)
        }

        let dayString = TodoDate.dayString(from: resolvedDate, calendar: calendar)

        // Remove the matched date first (replacing with a space sentinel so adjacent tokens don't merge falsely),
        // then search for time on the remaining text or original text.
        var working = trimmed
        if let dateRange = dateMatch?.range {
            working.replaceSubrange(dateRange, with: " ")
        }

        let timeMatch = matchTime(in: working, impliedPeriod: dateMatch?.impliedPeriod)
        if let timeRange = timeMatch?.range {
            working.replaceSubrange(timeRange, with: " ")
        }

        let cleaned = cleanRemainingTitle(working, fallback: trimmed)
        return Result(
            day: dayString,
            minutes: timeMatch?.minutes,
            cleaned: cleaned
        )
    }

    private enum DayPeriod: Sendable {
        case morning
        case noon
        case afternoon
        case evening
    }

    private struct DateMatch {
        let date: Date
        let range: Range<String.Index>
        let impliedPeriod: DayPeriod?
    }

    private struct TimeMatch {
        let minutes: Int
        let range: Range<String.Index>
    }

    private func matchDate(in text: String) -> DateMatch? {
        let startOfToday = calendar.startOfDay(for: now)

        // 1. Explicit full date: YYYY年M月D日 / YYYY-MM-DD / YYYY/M/D
        if let match = firstRegexMatch(
            #"(\d{4})\s*[-/年]\s*(\d{1,2})\s*[-/月]\s*(\d{1,2})\s*[日号]?(?:之?前|以前)?"#,
            in: text
        ),
           match.captures.count == 3,
           let year = Int(match.captures[0]),
           let month = Int(match.captures[1]),
           let day = Int(match.captures[2]),
           let date = makeValidDate(year: year, month: month, day: day) {
            return DateMatch(date: date, range: match.range, impliedPeriod: nil)
        }

        // 2. Explicit month + day: M月D日 / M月D号 (Arabic or Chinese numerals)
        if let match = firstRegexMatch(
            #"([零〇一二三四五六七八九十\d]{1,3})月([零〇一二三四五六七八九十\d]{1,3})[日号](?:之?前|以前)?"#,
            in: text
        ),
           match.captures.count == 2,
           let month = Self.parseChineseInt(match.captures[0]),
           let day = Self.parseChineseInt(match.captures[1]) {
            var year = calendar.component(.year, from: now)
            if month == 1, calendar.component(.month, from: now) == 12 {
                year += 1
            }
            if let date = makeValidDate(year: year, month: month, day: day) {
                return DateMatch(date: date, range: match.range, impliedPeriod: nil)
            }
        }

        // 3. Relative day words (longest first)
        let relativePatterns: [(word: String, offset: Int, period: DayPeriod?)] = [
            ("大后天", 3, nil),
            ("后天", 2, nil),
            ("明天", 1, nil),
            ("明早", 1, .morning),
            ("明晚", 1, .evening),
            ("今天", 0, nil),
            ("今早", 0, .morning),
            ("今晚", 0, .evening)
        ]
        for item in relativePatterns {
            if let match = firstRegexMatch("\(item.word)(?:之?前|以前)?", in: text),
               let date = calendar.date(byAdding: .day, value: item.offset, to: startOfToday) {
                return DateMatch(date: date, range: match.range, impliedPeriod: item.period)
            }
        }

        // 4. Weekdays: 周X / 下周X / 本周X / 星期X / 礼拜X
        if let match = firstRegexMatch(
            #"(下周|下星期|下礼拜|本周|这周|这星期|这礼拜|周|星期|礼拜)([一二三四五六日天])(?:之?前|以前)?"#,
            in: text
        ),
           match.captures.count == 2,
           let date = resolveWeekday(prefix: match.captures[0], symbol: match.captures[1], startOfToday: startOfToday) {
            return DateMatch(date: date, range: match.range, impliedPeriod: nil)
        }

        // 5. Slash date M/D (bounded so ratios like 1/2 inside numbers aren't misread unless valid date)
        if let match = firstRegexMatch(
            #"(?:^|(?<=[\s，,、]))(1[0-2]|0?[1-9])/(3[01]|[12]\d|0?[1-9])(?:之?前|以前)?(?=$|[\s，,、上下早晚中\d])"#,
            in: text
        ),
           match.captures.count == 2,
           let month = Int(match.captures[0]),
           let day = Int(match.captures[1]) {
            var year = calendar.component(.year, from: now)
            if month == 1, calendar.component(.month, from: now) == 12 {
                year += 1
            }
            if let date = makeValidDate(year: year, month: month, day: day) {
                return DateMatch(date: date, range: match.range, impliedPeriod: nil)
            }
        }

        return nil
    }

    private func matchTime(in text: String, impliedPeriod: DayPeriod?) -> TimeMatch? {
        // 1. Colon time: (下午)? 14:30 / 2:30
        if let match = firstRegexMatch(
            #"(凌晨|早上|上午|中午|下午|傍晚|晚上)?\s*([01]?\d|2[0-3])\s*[:：]\s*([0-5]\d)(?:之?前|以前|前)?"#,
            in: text
        ),
           match.captures.count == 3,
           let rawHour = Int(match.captures[1]),
           let minute = Int(match.captures[2]) {
            let period = parsePeriod(match.captures[0]) ?? impliedPeriod
            let hour = adjustHour(rawHour, period: period)
            if (0...23).contains(hour), (0...59).contains(minute) {
                return TimeMatch(minutes: hour * 60 + minute, range: match.range)
            }
        }

        // 2. Spoken Chinese time: (下午)? 3点(半|15分|整)? / 两点半
        if let match = firstRegexMatch(
            #"(凌晨|早上|上午|中午|下午|傍晚|晚上)?\s*([零〇一二两三四五六七八九十\d]{1,3})\s*[点时](?:(半|整)|([零〇一二三四五六七八九十\d]{1,3})分?)?(?:之?前|以前|前)?"#,
            in: text
        ),
           match.captures.count == 4,
           let rawHour = Self.parseChineseInt(match.captures[1]),
           (0...23).contains(rawHour) {
            let minute: Int
            if match.captures[2] == "半" {
                minute = 30
            } else if !match.captures[3].isEmpty {
                guard let parsedMin = Self.parseChineseInt(match.captures[3]),
                      (0...59).contains(parsedMin) else {
                    return nil
                }
                minute = parsedMin
            } else {
                minute = 0
            }

            let period = parsePeriod(match.captures[0]) ?? impliedPeriod
            let hour = adjustHour(rawHour, period: period)
            if (0...23).contains(hour) {
                return TimeMatch(minutes: hour * 60 + minute, range: match.range)
            }
        }

        return nil
    }

    private func resolveWeekday(prefix: String, symbol: String, startOfToday: Date) -> Date? {
        let isoMap: [String: Int] = [
            "一": 1, "二": 2, "三": 3, "四": 4, "五": 5, "六": 6, "日": 7, "天": 7
        ]
        guard let targetISO = isoMap[symbol] else { return nil }

        // Gregorian weekday: Sunday = 1 ... Saturday = 7 -> ISO: Monday = 1 ... Sunday = 7
        let gregorianWeekday = calendar.component(.weekday, from: startOfToday)
        let currentISO = ((gregorianWeekday + 5) % 7) + 1
        guard let mondayOfThisWeek = calendar.date(byAdding: .day, value: -(currentISO - 1), to: startOfToday),
              let thisWeekTarget = calendar.date(byAdding: .day, value: targetISO - 1, to: mondayOfThisWeek) else {
            return nil
        }

        if prefix.hasPrefix("下") {
            return calendar.date(byAdding: .day, value: 7, to: thisWeekTarget)
        }
        if prefix.hasPrefix("本") || prefix.hasPrefix("这") {
            return thisWeekTarget
        }
        return thisWeekTarget >= startOfToday
            ? thisWeekTarget
            : calendar.date(byAdding: .day, value: 7, to: thisWeekTarget)
    }

    private func parsePeriod(_ token: String) -> DayPeriod? {
        switch token {
        case "凌晨", "早上", "上午": .morning
        case "中午": .noon
        case "下午", "傍晚": .afternoon
        case "晚上": .evening
        default: nil
        }
    }

    private func adjustHour(_ hour: Int, period: DayPeriod?) -> Int {
        guard let period else { return hour }
        switch period {
        case .morning:
            return hour
        case .noon:
            if (1...3).contains(hour) { return hour + 12 }
            return hour
        case .afternoon:
            if (1...11).contains(hour) { return hour + 12 }
            return hour
        case .evening:
            if (1...11).contains(hour) { return hour + 12 }
            if hour == 12 { return 0 }
            return hour
        }
    }

    private func makeValidDate(year: Int, month: Int, day: Int) -> Date? {
        guard (1...12).contains(month), (1...31).contains(day) else { return nil }
        var comps = DateComponents()
        comps.calendar = calendar
        comps.timeZone = calendar.timeZone
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = 12
        guard let date = calendar.date(from: comps),
              calendar.component(.year, from: date) == year,
              calendar.component(.month, from: date) == month,
              calendar.component(.day, from: date) == day else {
            return nil
        }
        return date
    }

    private func cleanRemainingTitle(_ raw: String, fallback: String) -> String {
        let collapsed = raw
            .replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s*([，,、：:；;])\s*"#, with: "$1", options: .regularExpression)

        let leadingPunctuation = CharacterSet(charactersIn: " ，,、：:；;·-—")
        let trailingPunctuation = CharacterSet(charactersIn: " ，,、：:；;·-—")

        var result = collapsed
        while let first = result.unicodeScalars.first, leadingPunctuation.contains(first) {
            result.removeFirst()
        }
        while let last = result.unicodeScalars.last, trailingPunctuation.contains(last) {
            result.removeLast()
        }
        if result.hasPrefix("的"), result.count > 1 {
            result.removeFirst()
        }
        return result.isEmpty ? fallback : result
    }

    static func extractVisibleAnchorDate(from ocrText: String, calendar: Calendar = .current) -> Date? {
        guard let regex = try? NSRegularExpression(pattern: #"(\d{4})\s*[-/年]\s*(\d{1,2})\s*[-/月]\s*(\d{1,2})\s*日?\s*\d{1,2}:\d{2}"#) else {
            return nil
        }
        let nsRange = NSRange(ocrText.startIndex..<ocrText.endIndex, in: ocrText)
        guard let match = regex.firstMatch(in: ocrText, range: nsRange),
              match.numberOfRanges == 4,
              let yRange = Range(match.range(at: 1), in: ocrText),
              let mRange = Range(match.range(at: 2), in: ocrText),
              let dRange = Range(match.range(at: 3), in: ocrText),
              let year = Int(ocrText[yRange]),
              let month = Int(ocrText[mRange]),
              let day = Int(ocrText[dRange]) else {
            return nil
        }
        var comps = DateComponents()
        comps.calendar = calendar
        comps.timeZone = calendar.timeZone
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = 12
        return calendar.date(from: comps)
    }

    static func parseChineseInt(_ raw: String) -> Int? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let direct = Int(s) { return direct }

        let digitMap: [Character: Int] = [
            "零": 0, "〇": 0, "一": 1, "二": 2, "两": 2, "三": 3,
            "四": 4, "五": 5, "六": 6, "七": 7, "八": 8, "九": 9
        ]
        var chars = Array(s)
        chars.removeAll { $0 == "零" || $0 == "〇" }
        if chars.isEmpty { return s.isEmpty ? nil : 0 }
        if chars == ["十"] { return 10 }

        if let tenIndex = chars.firstIndex(of: "十") {
            let tens: Int
            if tenIndex == 0 {
                tens = 1
            } else if tenIndex == 1, let d = digitMap[chars[0]] {
                tens = d
            } else {
                return nil
            }

            let ones: Int
            if tenIndex == chars.count - 1 {
                ones = 0
            } else if tenIndex == chars.count - 2, let d = digitMap[chars[tenIndex + 1]] {
                ones = d
            } else {
                return nil
            }
            return tens * 10 + ones
        }

        if chars.count == 1, let d = digitMap[chars[0]] {
            return d
        }
        return nil
    }

    private struct RegexCaptureMatch {
        let range: Range<String.Index>
        let captures: [String]
    }

    private func firstRegexMatch(_ pattern: String, in text: String) -> RegexCaptureMatch? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: nsRange),
              let fullRange = Range(match.range(at: 0), in: text) else {
            return nil
        }
        var captures: [String] = []
        for index in 1..<match.numberOfRanges {
            let subRange = match.range(at: index)
            if subRange.location != NSNotFound, let range = Range(subRange, in: text) {
                captures.append(String(text[range]))
            } else {
                captures.append("")
            }
        }
        return RegexCaptureMatch(range: fullRange, captures: captures)
    }
}
