import XCTest
import SwiftData
@testable import BubbleTodo

final class TodoDomainTests: XCTestCase {
    private enum TestError: Error {
        case unavailable
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 60 * 60)!
        calendar.locale = Locale(identifier: "zh-Hans-CN")
        return calendar
    }

    func testDayStringRoundTripsWithFixedCalendar() throws {
        let components = DateComponents(
            calendar: calendar,
            timeZone: calendar.timeZone,
            year: 2026,
            month: 7,
            day: 18,
            hour: 17
        )
        let date = try XCTUnwrap(calendar.date(from: components))

        XCTAssertEqual(TodoDate.dayString(from: date, calendar: calendar), "2026-07-18")
        XCTAssertNotNil(TodoDate.date(from: "2026-07-18", calendar: calendar))
    }

    func testStrictModelOutputDecoderAcceptsCalendarDraft() throws {
        let json = #"{"items":[{"title":"确认排片并购买电影票","date":"2026-07-18","time":"17:00","note":"周三看到排片后购买"}]}"#

        let drafts = try StrictModelOutputDecoder.decode(Data(json.utf8), modelVersion: "test-1")

        XCTAssertEqual(drafts.count, 1)
        XCTAssertEqual(drafts[0].title, "确认排片并购买电影票")
        XCTAssertEqual(drafts[0].dueDay, "2026-07-18")
        XCTAssertEqual(drafts[0].dueTimeMinutes, 17 * 60)
        XCTAssertEqual(drafts[0].modelVersion, "test-1")
    }

    func testStrictModelOutputDecoderRejectsUnknownKeys() {
        let json = #"{"items":[{"title":"买票","date":null,"time":null,"note":null,"owner":"阿哲"}]}"#

        XCTAssertThrowsError(
            try StrictModelOutputDecoder.decode(Data(json.utf8), modelVersion: "test-1")
        ) { error in
            guard case ModelOutputError.unknownKeys = error else {
                return XCTFail("Expected unknownKeys, got \(error)")
            }
        }
    }

    func testOCRFallbackIgnoresChatChromeAndJoinsWrappedAction() async throws {
        let anchor = try XCTUnwrap(calendar.date(from: DateComponents(
            calendar: calendar, timeZone: calendar.timeZone,
            year: 2026, month: 7, day: 19, hour: 10
        )))
        let ocrText = """
        <
        产品项目群
        4 人
        7月21日下午两点半，先把评审材料
        发群里。
        输入消息
        """

        let result = try await TodoExtractionService().extract(
            ocrText: ocrText,
            conversationAnchorDate: anchor
        )

        XCTAssertTrue(result.usedFallback)
        XCTAssertEqual(result.drafts.first?.title, "先把评审材料发群里。")
        XCTAssertEqual(result.drafts.first?.dueDay, "2026-07-21")
        XCTAssertEqual(result.drafts.first?.dueTimeMinutes, 14 * 60 + 30)
    }

    func testChineseDateParserExtractsRelativeWeekdayAndExplicitDateTime() throws {
        let anchor = try XCTUnwrap(calendar.date(from: DateComponents(
            calendar: calendar, timeZone: calendar.timeZone,
            year: 2026, month: 7, day: 18, hour: 12
        )))
        let parser = ChineseDateParser(now: anchor, calendar: calendar)

        let tomorrowMeeting = parser.parse("明天下午3点开会")
        XCTAssertEqual(tomorrowMeeting.day, "2026-07-19")
        XCTAssertEqual(tomorrowMeeting.minutes, 15 * 60)
        XCTAssertEqual(tomorrowMeeting.cleaned, "开会")

        let nextMonday = parser.parse("下周一前提交材料")
        XCTAssertEqual(nextMonday.day, "2026-07-20")
        XCTAssertNil(nextMonday.minutes)
        XCTAssertEqual(nextMonday.cleaned, "提交材料")

        let explicitDate = parser.parse("7月21日下午两点半发群里")
        XCTAssertEqual(explicitDate.day, "2026-07-21")
        XCTAssertEqual(explicitDate.minutes, 14 * 60 + 30)
        XCTAssertEqual(explicitDate.cleaned, "发群里")

        let isolatedTime = parser.parse("下午3点开会")
        XCTAssertNil(isolatedTime.day)
        XCTAssertNil(isolatedTime.minutes)
        XCTAssertEqual(isolatedTime.cleaned, "下午3点开会")
    }

    func testFallbackJoinsForwardWrappedWeekdayTimePhrase() async throws {
        let anchor = try XCTUnwrap(calendar.date(from: DateComponents(
            calendar: calendar, timeZone: calendar.timeZone,
            year: 2026, month: 7, day: 18, hour: 12
        )))
        let ocrText = """
        记得提交全链路验收材料，周一下
        午三点前
        """

        let result = try await TodoExtractionService().extract(
            ocrText: ocrText,
            conversationAnchorDate: anchor
        )

        XCTAssertTrue(result.usedFallback)
        XCTAssertEqual(result.drafts.first?.title, "记得提交全链路验收材料")
        XCTAssertEqual(result.drafts.first?.dueDay, "2026-07-20")
        XCTAssertEqual(result.drafts.first?.dueTimeMinutes, 15 * 60)
    }

    func testModelManifestAcceptsExpandedOcrLimitAndMinorContractVersion() throws {
        let validJSON = """
        {
          "model_name": "TodoExtractor",
          "model_version": "1.2.0",
          "input_contract_version": "1.1.0",
          "output_contract_version": "1.2.0",
          "maximum_ocr_characters": 12000,
          "maximum_image_count": 2,
          "input_features": { "request_text": "prompt" },
          "output_features": { "json_text": "response" }
        }
        """
        let manifest = try ModelResourceLoader.loadManifest(from: Data(validJSON.utf8))
        XCTAssertEqual(manifest.maximumOcrCharacters, 12_000)
        XCTAssertEqual(manifest.maximumImageCount, 2)

        let invalidJSON = validJSON.replacingOccurrences(of: "12000", with: "50000")
        XCTAssertThrowsError(try ModelResourceLoader.loadManifest(from: Data(invalidJSON.utf8)))
    }

    func testVisionOCRPropagatesTaskCancellation() async throws {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let context = try XCTUnwrap(CGContext(
            data: nil, width: 16, height: 16, bitsPerComponent: 8, bytesPerRow: 64,
            space: colorSpace, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        let cgImage = try XCTUnwrap(context.makeImage())
        let service = VisionOCRService()

        let task = Task {
            try await service.recognizeText(in: cgImage)
        }
        task.cancel()

        do {
            _ = try await task.value
            XCTFail("Cancelled OCR task must throw CancellationError")
        } catch is CancellationError {
            // Expected
        }
    }

    func testFallbackReturnsEmptyWhenNoActionFound() async throws {
        let result = try await TodoExtractionService().extract(
            ocrText: "今天天气不错\n哈哈哈\n输入消息"
        )
        XCTAssertTrue(result.usedFallback)
        XCTAssertTrue(result.drafts.isEmpty)
    }

    func testFallbackIgnoresGenericGroupMemberCount() async throws {
        let result = try await TodoExtractionService().extract(
            ocrText: "周末徒步群\n(12)\n记得带上雨伞"
        )
        XCTAssertTrue(result.usedFallback)
        XCTAssertEqual(result.drafts.first?.title, "记得带上雨伞")
    }

    func testModelFailureFallsBackToOCRRulesInsteadOfThrowing() async throws {
        let service = TodoExtractionService { _ in
            ("{broken-json", "1.0.0")
        }
        let result = try await service.extract(ocrText: "记得提交周报")
        XCTAssertTrue(result.usedFallback)
        XCTAssertEqual(result.drafts.first?.title, "记得提交周报")
    }

    func testModelCancellationRethrowsCancellationError() async {
        let service = TodoExtractionService { _ in
            throw CancellationError()
        }
        do {
            _ = try await service.extract(ocrText: "记得提交周报")
            XCTFail("CancellationError must propagate")
        } catch is CancellationError {
            // Expected
        } catch {
            XCTFail("Expected CancellationError, got \(error)")
        }
    }

    @MainActor
    func testReviewSaveUsesQueuedImportIDAndMarksReviewed() throws {
        let container = try PersistenceContainerFactory.makeInMemory()
        let context = container.mainContext
        let queuedID = UUID()
        try ImportPersistence.save(
            drafts: [TodoDraft(title: "确认合同")],
            id: queuedID,
            fingerprint: "fp-review",
            needsReview: false,
            in: context
        )
        XCTAssertNotNil(try ImportPersistence.receipt(id: queuedID, in: context))
        let savedItems = try context.fetch(FetchDescriptor<TodoItem>())
        XCTAssertEqual(savedItems.count, 1)
        XCTAssertFalse(savedItems[0].needsReview)
    }

    func testReminderSchedulerCalculatesLeadTimeMidnightRollbackAndImminentFallback() throws {
        let now = try XCTUnwrap(calendar.date(from: DateComponents(
            calendar: calendar, timeZone: calendar.timeZone,
            year: 2026, month: 7, day: 18, hour: 12, minute: 0
        )))

        // 1. Standard 15-minute lead time: 15:00 -> 14:45
        let normal = ReminderScheduler.plannedNotification(
            dueDay: "2026-07-18",
            dueTimeMinutes: 15 * 60,
            isCompleted: false,
            leadMinutes: 15,
            now: now,
            calendar: calendar
        )
        XCTAssertEqual(normal?.fireComponents.day, 18)
        XCTAssertEqual(normal?.fireComponents.hour, 14)
        XCTAssertEqual(normal?.fireComponents.minute, 45)

        // 2. Midnight rollback: 2026-07-19 00:05 with 15m lead -> 2026-07-18 23:50
        let midnight = ReminderScheduler.plannedNotification(
            dueDay: "2026-07-19",
            dueTimeMinutes: 5,
            isCompleted: false,
            leadMinutes: 15,
            now: now,
            calendar: calendar
        )
        XCTAssertEqual(midnight?.fireComponents.day, 18)
        XCTAssertEqual(midnight?.fireComponents.hour, 23)
        XCTAssertEqual(midnight?.fireComponents.minute, 50)

        // 3. Imminent due time (12:02 while lead is 15m and now is 12:00) -> fires at 12:02
        let imminent = ReminderScheduler.plannedNotification(
            dueDay: "2026-07-18",
            dueTimeMinutes: 12 * 60 + 2,
            isCompleted: false,
            leadMinutes: 15,
            now: now,
            calendar: calendar
        )
        XCTAssertEqual(imminent?.fireComponents.hour, 12)
        XCTAssertEqual(imminent?.fireComponents.minute, 2)

        // 4. Completed or undated returns nil
        XCTAssertNil(ReminderScheduler.plannedNotification(
            dueDay: "2026-07-18",
            dueTimeMinutes: 15 * 60,
            isCompleted: true,
            leadMinutes: 15,
            now: now,
            calendar: calendar
        ))
        XCTAssertNil(ReminderScheduler.plannedNotification(
            dueDay: nil,
            dueTimeMinutes: nil,
            isCompleted: false,
            leadMinutes: 15,
            now: now,
            calendar: calendar
        ))
    }

    func testTimelineSeparatesOverdueTodayAndUnscheduled() throws {
        let nowComponents = DateComponents(
            calendar: calendar,
            timeZone: calendar.timeZone,
            year: 2026,
            month: 7,
            day: 18,
            hour: 12
        )
        let now = try XCTUnwrap(calendar.date(from: nowComponents))
        let overdue = TodoItem(title: "上午事项", dueDay: "2026-07-18", dueTimeMinutes: 9 * 60)
        let today = TodoItem(title: "下午事项", dueDay: "2026-07-18", dueTimeMinutes: 17 * 60)
        let unscheduled = TodoItem(title: "待安排")

        let sections = TodoTimelineSection.build(
            from: [today, unscheduled, overdue],
            now: now,
            calendar: calendar,
            showCompleted: false
        )

        XCTAssertEqual(sections.map(\.id), ["overdue", "today", "unscheduled"])
        XCTAssertEqual(sections.first?.items.first?.title, "上午事项")
    }

    func testOverdueItemsSortByDayBeforeTime() throws {
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 12)))
        let items = [
            TodoItem(title: "昨天早上", dueDay: "2026-12-30", dueTimeMinutes: 9 * 60),
            TodoItem(title: "月初晚上", dueDay: "2026-12-01", dueTimeMinutes: 18 * 60),
            TodoItem(title: "月中全天", dueDay: "2026-12-10"),
            TodoItem(title: "月初早上", dueDay: "2026-12-01", dueTimeMinutes: 8 * 60)
        ]
        let sections = TodoTimelineSection.build(from: items, now: now, calendar: calendar, showCompleted: false)
        XCTAssertEqual(sections.map(\.id), ["overdue"])
        XCTAssertEqual(sections.first?.items.map(\.title), ["月初早上", "月初晚上", "月中全天", "昨天早上"])
    }

    @MainActor
    func testPersistenceFailureIsExposedInsteadOfUsingTemporaryStorage() {
        let bootstrapper = PersistenceBootstrapper {
            throw TestError.unavailable
        }

        guard case .unavailable = bootstrapper.state else {
            return XCTFail("Persistent store failures must remain visible to the user.")
        }
    }

    func testShortcutImportStoreRoundTripsPendingImage() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = ShortcutImportStore(directoryURL: directory)
        let expectedData = Data([0x89, 0x50, 0x4E, 0x47])
        let expectedID = try await store.enqueue(
            imageData: expectedData,
            originalFilename: "聊天截图.png"
        )

        let payload = try await store.takePendingImport()

        XCTAssertEqual(payload?.id, expectedID)
        XCTAssertEqual(payload?.imageData, expectedData)
        XCTAssertEqual(payload?.originalFilename, "聊天截图.png")
        let consumedAgain = try await store.takePendingImport()
        XCTAssertEqual(consumedAgain?.id, expectedID, "Reading must retain the recoverable job")
        try await store.complete(expectedID)
        let acknowledged = try await store.takePendingImport()
        XCTAssertNil(acknowledged)
    }

    func testShortcutImportStoreQueuesScreenshotsInOrder() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = ShortcutImportStore(directoryURL: directory)
        let firstID = try await store.enqueue(imageData: Data([0x01]), originalFilename: "第一张.png")
        try await store.enqueue(imageData: Data([0x02]), originalFilename: "最新截图.png")

        let payload = try await store.takePendingImport()

        XCTAssertEqual(payload?.imageData, Data([0x01]))
        try await store.complete(firstID)
        let next = try await store.takePendingImport()
        XCTAssertEqual(next?.originalFilename, "最新截图.png")
    }

    func testDuplicatePendingImageSharesJobAndSurvivesRestart() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ShortcutImportStore(directoryURL: directory)
        let first = try await store.enqueue(imageData: Data([1, 2]), originalFilename: "a.png")
        let second = try await store.enqueue(imageData: Data([1, 2]), originalFilename: "renamed.png")
        XCTAssertEqual(first, second)
        let restarted = ShortcutImportStore(directoryURL: directory)
        let recovered = try await restarted.takePendingImport()
        XCTAssertEqual(recovered?.id, first)
        let count = try await restarted.pendingCount()
        XCTAssertEqual(count, 1)
    }

    func testPausedJobDoesNotBlockLaterImageAndCanResume() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ShortcutImportStore(directoryURL: directory)
        let first = try await store.enqueue(imageData: Data([1]), originalFilename: "a")
        let second = try await store.enqueue(imageData: Data([2]), originalFilename: "b")
        try await store.pause(first)
        let available = try await store.takePendingImport()
        XCTAssertEqual(available?.id, second)
        let restarted = ShortcutImportStore(directoryURL: directory)
        try await restarted.resumeAll()
        let resumed = try await restarted.takePendingImport()
        XCTAssertEqual(resumed?.id, first)
    }

    func testCorruptImageIsPausedWithoutDeletingOtherJobs() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ShortcutImportStore(directoryURL: directory)
        let first = try await store.enqueue(imageData: Data([1]), originalFilename: "a")
        let second = try await store.enqueue(imageData: Data([2]), originalFilename: "b")
        try Data([9]).write(to: directory.appendingPathComponent("\(first.uuidString).image"))
        do {
            _ = try await store.takePendingImport()
            XCTFail("Corrupt data must not be recognized")
        } catch { XCTAssertTrue(error is ShortcutImportError) }
        let next = try await store.takePendingImport()
        XCTAssertEqual(next?.id, second)
        let count = try await store.pendingCount()
        XCTAssertEqual(count, 2)
    }

    @MainActor
    func testImportReceiptPreventsDoubleCommitAndUndoIsBatchScoped() throws {
        let container = try PersistenceContainerFactory.makeInMemory()
        let context = container.mainContext
        let id = UUID()
        let drafts = [TodoDraft(title: "开会"), TodoDraft(title: "提交材料")]
        try ImportPersistence.save(drafts: drafts, id: id, fingerprint: "same", needsReview: true, in: context)
        try ImportPersistence.save(drafts: drafts, id: id, fingerprint: "same", needsReview: true, in: context)
        let manual = TodoItem(title: "手动事项")
        context.insert(manual)
        try context.save()
        let items = try context.fetch(FetchDescriptor<TodoItem>())
        XCTAssertEqual(items.count, 3)
        XCTAssertEqual(items.filter(\.needsReview).count, 2)
        XCTAssertNotNil(try ImportPersistence.duplicate(fingerprint: "same", in: context))
        try ImportPersistence.undo(id: id, in: context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<TodoItem>()).map(\.title), ["手动事项"])
        XCTAssertNil(try ImportPersistence.duplicate(fingerprint: "same", in: context))
        // Late replay after undo must not resurrect the batch.
        try ImportPersistence.save(drafts: drafts, id: id, fingerprint: "same", needsReview: true, in: context)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<TodoItem>()), 1)
    }

    @MainActor
    func testExplicitReimportUsesNewBatchAndEmptyResultsHaveReceipt() throws {
        let container = try PersistenceContainerFactory.makeInMemory()
        let context = container.mainContext
        let first = UUID(), second = UUID()
        try ImportPersistence.save(drafts: [TodoDraft(title: "买票")], id: first,
            fingerprint: "same", needsReview: true, in: context)
        try ImportPersistence.save(drafts: [TodoDraft(title: "买票")], id: second,
            fingerprint: "same", needsReview: true, in: context)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<TodoItem>()), 2)
        let emptyID = UUID()
        try ImportPersistence.save(drafts: [], id: emptyID, fingerprint: "empty", needsReview: false, in: context)
        XCTAssertEqual(try ImportPersistence.receipt(id: emptyID, in: context)?.itemCount, 0)
    }

    func testQueueLimitDoesNotDropAcceptedImages() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ShortcutImportStore(directoryURL: directory)
        for i in 0..<20 { try await store.enqueue(imageData: Data([UInt8(i)]), originalFilename: "image") }
        do {
            try await store.enqueue(imageData: Data([21]), originalFilename: "overflow")
            XCTFail("Queue must reject overflow")
        } catch { XCTAssertTrue(error is ShortcutImportError) }
        let count = try await store.pendingCount()
        XCTAssertEqual(count, 20)
    }
}
