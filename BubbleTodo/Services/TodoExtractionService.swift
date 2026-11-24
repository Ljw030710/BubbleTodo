import Foundation

struct ExtractionResult {
    let drafts: [TodoDraft]
    let usedFallback: Bool
}

enum ModelOutputError: LocalizedError {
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
    private let runner = CoreMLRawModelRunner()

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

        do {
            let output = try await runner.run(request: request)
            let drafts = try StrictModelOutputDecoder.decode(
                Data(output.json.utf8),
                modelVersion: output.modelVersion
            )
            return ExtractionResult(drafts: drafts, usedFallback: false)
        } catch ModelRuntimeError.manifestMissing {
            return fallbackResult(ocrText: ocrText)
        } catch ModelRuntimeError.modelMissing {
            return fallbackResult(ocrText: ocrText)
        }
    }

    private func fallbackResult(ocrText: String) -> ExtractionResult {
        let lines = ocrText
            .split(whereSeparator: \.isNewline)
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let ignoredChrome = Set([
            "输入消息", "发送", "更多", "返回", "产品项目群", "4人"
        ])
        let meaningfulLines = lines.filter { line in
            let compact = line.replacingOccurrences(of: " ", with: "")
            guard compact.count >= 2,
                  !ignoredChrome.contains(compact),
                  compact.range(of: #"^\d{1,2}:\d{2}$"#, options: .regularExpression) == nil,
                  compact.range(of: #"^[<>…·•._-]+$"#, options: .regularExpression) == nil else {
                return false
            }
            return compact.range(of: #"[\p{L}\p{N}]"#, options: .regularExpression) != nil
        }

        let actionMarkers = [
            "记得", "别忘", "确认", "提交", "参加", "预约", "联系", "回复",
            "购买", "开会", "见面", "提醒", "完成", "发送", "带上", "发", "买"
        ]
        let actionIndex = meaningfulLines.firstIndex { line in
            actionMarkers.contains { line.contains($0) }
        }

        let candidate: String
        if let actionIndex {
            let actionLine = meaningfulLines[actionIndex]
            if actionLine.count <= 14, actionIndex > 0 {
                let previousLine = meaningfulLines[actionIndex - 1]
                let sentenceEndings = CharacterSet(charactersIn: "。！？!?；;")
                let previousEndsSentence = previousLine.unicodeScalars.last.map {
                    sentenceEndings.contains($0)
                } ?? true
                let combined = previousLine + actionLine
                candidate = !previousEndsSentence && combined.count <= 60
                    ? combined
                    : actionLine
            } else {
                candidate = actionLine
            }
        } else {
            candidate = meaningfulLines.first ?? "确认聊天中的安排"
        }

        let title = String(candidate.prefix(60))
        let notePrefix = "模型尚未接入；请根据 OCR 原文人工确认："
        let remaining = max(0, 120 - notePrefix.count)
        let compactText = ocrText.replacingOccurrences(of: "\n", with: " ")
        let note = notePrefix + String(compactText.prefix(remaining))

        return ExtractionResult(
            drafts: [TodoDraft(title: title, note: note)],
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
