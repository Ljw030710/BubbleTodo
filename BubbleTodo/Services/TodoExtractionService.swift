import Foundation
import OSLog

struct ExtractionResult: Sendable {
    let drafts: [TodoDraft]
    let usedFallback: Bool
}

enum ModelOutputError: LocalizedError, Sendable {
    case invalidJSON
    case unknownKeys
    case invalidItemCount
    case invalidTitle
    case invalidDate
    case invalidTime
    case invalidDateTimeCombination
    case noteTooLong

    var errorDescription: String? {
        switch self {
        case .invalidJSON: "模型输出不是完整的 JSON 对象。"
        case .unknownKeys: "模型输出包含协议外字段。"
        case .invalidItemCount: "模型一次最多只能返回 8 条待办。"
        case .invalidTitle: "模型返回了空标题或过长标题。"
        case .invalidDate: "模型返回的日期格式不正确。"
        case .invalidTime: "模型返回的时间格式不正确。"
        case .invalidDateTimeCombination: "没有日期时不能单独保存时间。"
        case .noteTooLong: "模型返回的备注超过 120 字。"
        }
    }
}

actor TodoExtractionService {
    typealias ModelRunner = @Sendable (ExtractionRequest) async throws -> (json: String, modelVersion: String)

    private static let logger = Logger(subsystem: "com.hygge.BubbleTodo", category: "extraction")
    private let runModel: ModelRunner

    init(runModel: ModelRunner? = nil) {
        if let runModel {
            self.runModel = runModel
        } else {
            let runner = CoreMLRawModelRunner()
            self.runModel = { request in
                try await runner.run(request: request)
            }
        }
    }

    func extract(
        ocrText: String,
        conversationAnchorDate: Date? = nil
    ) async throws -> ExtractionResult {
        let timeZone = TimeZone.current
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = timeZone
        formatter.formatOptions = [.withInternetDateTime]

        let request = ExtractionRequest(
            contractVersion: "1.0.0",
            conversationAnchorDatetime: conversationAnchorDate.map(formatter.string(from:)),
            anchorSource: conversationAnchorDate == nil ? .importFallback : .userConfirmed,
            anchorReliable: conversationAnchorDate != nil,
            importedAt: formatter.string(from: .now),
            timezone: timeZone.identifier,
            locale: Locale.current.identifier,
            imageCount: 1,
            ocrText: ocrText
        )

#if DEBUG
        if let demoJSON = ShortcutAutoSaveDemo.simulatedModelOutputJSON {
            do {
                let drafts = try StrictModelOutputDecoder.decode(
                    Data(demoJSON.utf8),
                    modelVersion: "demo-model-1.0"
                )
                return ExtractionResult(drafts: drafts, usedFallback: false)
            } catch {
                Self.logger.error("Simulated model output invalid, falling back: \(String(describing: type(of: error)), privacy: .public)")
                return fallbackResult(ocrText: ocrText, conversationAnchorDate: conversationAnchorDate)
            }
        }
#endif

        do {
            let output = try await runModel(request)
            let drafts = try StrictModelOutputDecoder.decode(
                Data(output.json.utf8),
                modelVersion: output.modelVersion
            )
            return ExtractionResult(drafts: drafts, usedFallback: false)
        } catch is CancellationError {
            throw CancellationError()
        } catch ModelRuntimeError.manifestMissing, ModelRuntimeError.modelMissing {
            return fallbackResult(ocrText: ocrText, conversationAnchorDate: conversationAnchorDate)
        } catch {
            Self.logger.error("Model extraction failed, falling back to OCR rules: \(String(describing: type(of: error)), privacy: .public)")
            return fallbackResult(ocrText: ocrText, conversationAnchorDate: conversationAnchorDate)
        }
    }

    private func fallbackResult(ocrText: String, conversationAnchorDate: Date? = nil) -> ExtractionResult {
        let lines = ocrText
            .split(whereSeparator: \.isNewline)
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let ignoredChrome: Set<String> = [
            "输入消息", "发送", "更多", "返回", "按住说话", "表情"
        ]

        func isMemberCount(_ compact: String) -> Bool {
            compact.range(of: #"^[（(]\d{1,4}[)）]人?$|^\d{1,4}人$"#, options: .regularExpression) != nil
        }

        func isChrome(_ compact: String) -> Bool {
            if ignoredChrome.contains(compact) { return true }
            if isMemberCount(compact) { return true }
            // Group title with inline member count, e.g. "周末徒步群(12)"
            if compact.range(of: #"^.{1,20}[（(]\d{1,4}[)）]$"#, options: .regularExpression) != nil { return true }
            // Status bar & standalone chat timestamps
            if compact.range(of: #"^\d{1,2}:\d{2}$|^\d{1,3}%$|^(5G|4G|LTE|Wi-?Fi)$"#, options: .regularExpression) != nil {
                return true
            }
            if compact.range(of: #"^(?:\d{4}年)?\d{1,2}月\d{1,2}日\d{1,2}:\d{2}$"#, options: .regularExpression) != nil {
                return true
            }
            return false
        }

        var meaningfulLines: [String] = []
        for (index, line) in lines.enumerated() {
            let compact = line.replacingOccurrences(of: " ", with: "")
            // If the immediately following line is a group member count (e.g. "4 人" or "(12)"),
            // this short header line is the chat group title in the navigation bar.
            if index + 1 < lines.count {
                let nextCompact = lines[index + 1].replacingOccurrences(of: " ", with: "")
                if compact.count <= 20, isMemberCount(nextCompact) {
                    continue
                }
            }
            guard compact.count >= 2,
                  !isChrome(compact),
                  compact.range(of: #"^[<>…·•._-]+$"#, options: .regularExpression) == nil,
                  compact.range(of: #"[\p{L}\p{N}]"#, options: .regularExpression) != nil else {
                continue
            }
            meaningfulLines.append(line)
        }

        let actionMarkers = [
            "记得", "别忘", "确认", "提交", "参加", "预约", "联系", "回复",
            "购买", "开会", "见面", "提醒", "完成", "发送", "带上", "发", "买"
        ]
        guard let actionIndex = meaningfulLines.firstIndex(where: { line in
            actionMarkers.contains { line.contains($0) }
        }) else {
            return ExtractionResult(drafts: [], usedFallback: true)
        }

        let sentenceEndings = CharacterSet(charactersIn: "。！？!?；;")
        func endsSentence(_ line: String) -> Bool {
            line.unicodeScalars.last.map { sentenceEndings.contains($0) } ?? true
        }

        let actionLine = meaningfulLines[actionIndex]
        var candidate: String
        if actionLine.count <= 14, actionIndex > 0 {
            let previousLine = meaningfulLines[actionIndex - 1]
            let combined = previousLine + actionLine
            candidate = !endsSentence(previousLine) && combined.count <= 60
                ? combined
                : actionLine
        } else {
            candidate = actionLine
        }

        // Join wrapped continuation on the following line when split mid-time/date phrase (e.g. "周一下\n午三点前").
        if !endsSentence(candidate), actionIndex + 1 < meaningfulLines.count {
            let nextLine = meaningfulLines[actionIndex + 1]
            let combined = candidate + nextLine
            let nextContinuesTimeOrDate = nextLine.range(
                of: #"^[午点时分号日前半整\d]"#,
                options: .regularExpression
            ) != nil
            let candidateEndsIncompletePhrase = candidate.range(
                of: #"(?:[，,、]|(?:下|本|这)?(?:周|星期|礼拜)[一二三四五六日天]?下?|[今明后][天早晚]?|[上下中]午?|晚上?|\d{1,2}月|\d{1,2}[点时]?)$"#,
                options: .regularExpression
            ) != nil
            if combined.count <= 60, nextContinuesTimeOrDate || candidateEndsIncompletePhrase {
                candidate = combined
            }
        }

        let anchorDate = conversationAnchorDate
            ?? ChineseDateParser.extractVisibleAnchorDate(from: ocrText)
            ?? .now
        let parsed = ChineseDateParser(now: anchorDate).parse(candidate)
        let resolvedTitle = parsed.day != nil ? parsed.cleaned : candidate
        let title = String(resolvedTitle.prefix(60))
        let notePrefix = "请结合原文核对："
        let remaining = max(0, 120 - notePrefix.count)
        let compactText = ocrText.replacingOccurrences(of: "\n", with: " ")
        let note = notePrefix + String(compactText.prefix(remaining))

        return ExtractionResult(
            drafts: [
                TodoDraft(
                    title: title,
                    dueDay: parsed.day,
                    dueTimeMinutes: parsed.minutes,
                    note: note
                )
            ],
            usedFallback: true
        )
    }
}

enum StrictModelOutputDecoder {
    static func decode(_ data: Data, modelVersion: String) throws -> [TodoDraft] {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ModelOutputError.invalidJSON
        }
        guard Set(object.keys) == Set(["items"]), let rawItems = object["items"] as? [[String: Any]] else {
            throw ModelOutputError.unknownKeys
        }
        guard rawItems.count <= 8 else { throw ModelOutputError.invalidItemCount }

        let expectedKeys = Set(["title", "date", "time", "note"])
        guard rawItems.allSatisfy({ Set($0.keys) == expectedKeys }) else {
            throw ModelOutputError.unknownKeys
        }

        let output: ModelOutput
        do {
            output = try JSONDecoder().decode(ModelOutput.self, from: data)
        } catch {
            throw ModelOutputError.invalidJSON
        }

        return try output.items.map { item in
            let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty, title.count <= 60 else { throw ModelOutputError.invalidTitle }
            guard item.note?.count ?? 0 <= 120 else { throw ModelOutputError.noteTooLong }

            if let date = item.date {
                guard isValidDate(date) else { throw ModelOutputError.invalidDate }
            }
            if let time = item.time {
                guard isValidTime(time) else { throw ModelOutputError.invalidTime }
            }
            guard item.date != nil || item.time == nil else {
                throw ModelOutputError.invalidDateTimeCombination
            }

            return TodoDraft(
                title: title,
                dueDay: item.date,
                dueTimeMinutes: item.time.flatMap(timeMinutes),
                note: item.note ?? "",
                modelVersion: modelVersion
            )
        }
    }

    private static func isValidDate(_ value: String) -> Bool {
        guard value.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil,
              let date = TodoDate.date(from: value) else {
            return false
        }
        return TodoDate.dayString(from: date) == value
    }

    private static func isValidTime(_ value: String) -> Bool {
        value.range(of: #"^(?:[01]\d|2[0-3]):[0-5]\d$"#, options: .regularExpression) != nil
    }

    private static func timeMinutes(_ value: String) -> Int? {
        let parts = value.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return nil }
        return parts[0] * 60 + parts[1]
    }
}
