import XCTest

final class BubbleTodoUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testLaunchReachesTimeline() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-TestInMemoryTimeline", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()

        let startButton = app.buttons["开始整理"]
        if startButton.waitForExistence(timeout: 2) {
            startButton.tap()
        }

        XCTAssertTrue(app.staticTexts["泡泡待办"].waitForExistence(timeout: 5),
                      "App should reach the main timeline after onboarding.")
    }

    @MainActor
    func testDarkModeSwipeDeleteAndUndoRestoresItem() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-TestInMemoryTimeline", "-uiUserInterfaceStyle", "Dark",
            "-AppleLanguages", "(zh-Hans)",
            "-AppleLocale", "zh_CN"
        ]
        app.launch()

        let startButton = app.buttons["开始整理"]
        if startButton.waitForExistence(timeout: 2) {
            startButton.tap()
        }

        XCTAssertTrue(app.staticTexts["泡泡待办"].waitForExistence(timeout: 5))

        if app.buttons["手动新建一条"].exists {
            app.buttons["手动新建一条"].tap()
        } else {
            app.buttons["手动新建"].tap()
        }

        let titleField = app.textFields["要做什么？"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 3))
        titleField.tap()
        titleField.typeText("测试滑动删除恢复")
        app.buttons["保存待办"].tap()

        let createdText = app.staticTexts["测试滑动删除恢复"]
        XCTAssertTrue(createdText.waitForExistence(timeout: 5))
        createdText.swipeLeft()
        if app.buttons["删除"].waitForExistence(timeout: 1) {
            app.buttons["删除"].tap()
        }

        XCTAssertTrue(app.staticTexts["已删除待办"].waitForExistence(timeout: 3))
        app.buttons["撤销"].tap()
        XCTAssertTrue(app.staticTexts["测试滑动删除恢复"].waitForExistence(timeout: 3))
    }

    @MainActor
    func testOverdueItemShowsItsDate() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-TestInMemoryTimeline", "-disable-notification-prompt",
                               "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()

        let create = app.buttons["手动新建一条"]
        XCTAssertTrue(create.waitForExistence(timeout: 5))
        create.tap()
        let titleField = app.textFields["要做什么？"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 3))
        titleField.tap()
        titleField.typeText("归还蓝牙音箱")
        app.switches["设置日期"].switches.firstMatch.tap()
        // The time defaults to the current minute, which has already started, so it is overdue.
        app.buttons["未设置"].tap()
        let parts = Calendar.current.dateComponents([.month, .day], from: .now)
        app.buttons["保存待办"].tap()

        XCTAssertTrue(app.staticTexts["已逾期"].waitForExistence(timeout: 5))
        let day = "\(parts.month ?? 0)月\(parts.day ?? 0)日"
        let card = app.buttons["todoReviewed"]
        XCTAssertTrue(card.label.contains(day), card.label)
        capture("逾期待办显示日期")
    }

    @MainActor
    func testEditorFitsTheScreenAtTheLargestTextSize() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-TestInMemoryTimeline", "-disable-notification-prompt",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
                               "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()

        let create = app.buttons["手动新建一条"]
        XCTAssertTrue(create.waitForExistence(timeout: 5))
        for _ in 0..<4 where !create.isHittable { app.swipeUp() }
        create.tap()
        let dateSwitch = app.switches["设置日期"].switches.firstMatch
        XCTAssertTrue(dateSwitch.waitForExistence(timeout: 3))
        dateSwitch.tap()

        let screen = app.windows.firstMatch.frame
        let picker = app.datePickers.firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 3))
        for (name, element) in [("标题", app.textFields["要做什么？"]), ("日期开关", dateSwitch),
                                ("日期", picker), ("保存", app.buttons["保存待办"])] {
            XCTAssertTrue(element.exists, name)
            XCTAssertGreaterThanOrEqual(element.frame.minX, screen.minX, name)
            XCTAssertLessThanOrEqual(element.frame.maxX, screen.maxX, name)
        }
        capture("最大字号编辑页")
    }

    @MainActor
    func testShortcutGuideIsReachable() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-TestInMemoryTimeline", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()

        let startButton = app.buttons["开始整理"]
        if startButton.waitForExistence(timeout: 2) {
            startButton.tap()
        }

        XCTAssertTrue(app.staticTexts["泡泡待办"].waitForExistence(timeout: 5))
        app.buttons["设置"].tap()
        XCTAssertTrue(app.staticTexts["设置"].waitForExistence(timeout: 3))

        let shortcutGuideButton = app.buttons["查看快捷指令完整流程"]
        XCTAssertTrue(shortcutGuideButton.waitForExistence(timeout: 3))
        if !shortcutGuideButton.isHittable {
            app.swipeUp()
        }
        shortcutGuideButton.tap()

        XCTAssertTrue(app.staticTexts["快捷指令自动整理"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["获取最新截图"].firstMatch.exists)
        XCTAssertTrue(app.staticTexts["识别并整理"].exists)
        capture("快捷指令完整流程-上")

        app.swipeUp()
        XCTAssertTrue(app.staticTexts["快捷指令中的动作顺序"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["确认后进入时间轴"].waitForExistence(timeout: 3))
        capture("快捷指令完整流程-下")
    }

    @MainActor
    func testCaptureShortcutAutoSaveJourney() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-demo-shortcut-auto-save",
            "-AppleLanguages", "(zh-Hans)",
            "-AppleLocale", "zh_CN"
        ]
        app.launchEnvironment["BUBBLE_DEMO_QUEUE"] = UUID().uuidString
        app.launch()

        XCTAssertTrue(app.staticTexts["聊天截图准备完成"].waitForExistence(timeout: 5))
        XCTAssertTrue(
            app.descendants(matching: .any)["产品项目群聊天截图"].exists
        )
        capture("01-手机聊天截图")

        let runShortcut = app.buttons["运行“聊天截图转待办”快捷指令"]
        XCTAssertTrue(runShortcut.waitForExistence(timeout: 3))
        runShortcut.tap()

        XCTAssertTrue(app.staticTexts["正在本机整理"].waitForExistence(timeout: 6))
        capture("03-正在本机识别")

        XCTAssertTrue(app.staticTexts["确认待办"].waitForExistence(timeout: 15))
        XCTAssertTrue(
            app.staticTexts["这张截图只做了文字识别，日期和时间可能没有找全，请逐条确认后再保存。"].exists
        )
        capture("04-降级结果手动确认")

        let saveButton = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '保存 '")).firstMatch
        XCTAssertTrue(saveButton.waitForExistence(timeout: 3))
        saveButton.tap()

        XCTAssertTrue(app.staticTexts["泡泡待办"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons.matching(identifier: "todoReviewed").firstMatch.waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["手动新建"].waitForExistence(timeout: 3))
        capture("05-单时间轴结果")
    }

    @MainActor
    func testDuplicateReviewAndUndoJourney() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demo-shortcut-auto-save", "-test-import-reliability",
                               "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launchEnvironment["BUBBLE_DEMO_QUEUE"] = UUID().uuidString
        app.launch()
        let run = app.buttons["运行“聊天截图转待办”快捷指令"]
        XCTAssertTrue(run.waitForExistence(timeout: 5))
        run.tap()

        // Fallback enters manual ReviewView instead of silently auto-saving
        XCTAssertTrue(app.staticTexts["确认待办"].waitForExistence(timeout: 20))
        let saveFirst = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '保存 '")).firstMatch
        XCTAssertTrue(saveFirst.waitForExistence(timeout: 3))
        saveFirst.tap()

        XCTAssertTrue(app.buttons["再次导入演示截图"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons.matching(identifier: "todoReviewed").firstMatch.waitForExistence(timeout: 5))

        // Duplicate screenshot is intercepted
        app.buttons["再次导入演示截图"].tap()
        XCTAssertTrue(app.staticTexts["这张截图已整理过"].waitForExistence(timeout: 5))
        capture("可靠性-重复截图拦截")

        // Explicit re-import followed by user discard must complete (remove) the queued job
        app.buttons["仍然重新识别（会新增待办）"].tap()
        XCTAssertTrue(app.staticTexts["确认待办"].waitForExistence(timeout: 20))
        app.buttons["返回"].firstMatch.tap()
        app.buttons["放弃且不保存"].tap()
        XCTAssertTrue(app.staticTexts["泡泡待办"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["继续处理"].exists)

        // Undo first batch from timeline removes imported items
        app.buttons["撤销最近一次导入"].tap()
        app.buttons.matching(identifier: "confirmUndoImport").firstMatch.tap()
        XCTAssertTrue(app.staticTexts["时间轴还是空的"].waitForExistence(timeout: 5))

        // Leaving mid-recognition pauses the job and allows resuming
        app.buttons["再次导入演示截图"].tap()
        XCTAssertTrue(app.staticTexts["正在本机整理"].waitForExistence(timeout: 5))
        app.buttons["返回"].firstMatch.tap()
        XCTAssertTrue(app.buttons["继续处理"].waitForExistence(timeout: 5))
        capture("可靠性-中断后继续处理")
        app.buttons["继续处理"].tap()
        XCTAssertTrue(app.staticTexts["确认待办"].waitForExistence(timeout: 20))
        let saveResumed = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '保存 '")).firstMatch
        XCTAssertTrue(saveResumed.waitForExistence(timeout: 3))
        saveResumed.tap()
        XCTAssertTrue(app.buttons.matching(identifier: "todoReviewed").firstMatch.waitForExistence(timeout: 5))
    }

    @MainActor
    func testModelShortcutRequiresExplicitConfirmation() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demo-shortcut-auto-save", "-demo-model-output", "-test-import-reliability",
                               "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launchEnvironment["BUBBLE_DEMO_QUEUE"] = UUID().uuidString
        app.launch()

        let run = app.buttons["运行“聊天截图转待办”快捷指令"]
        XCTAssertTrue(run.waitForExistence(timeout: 5))
        run.tap()

        XCTAssertTrue(app.staticTexts["确认待办"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.staticTexts["已自动保存 1 条待办"].exists)
        let save = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '保存 1 条'")).firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        XCTAssertTrue(app.buttons.matching(identifier: "todoReviewed").firstMatch.waitForExistence(timeout: 5))
        app.buttons["再次导入演示截图"].tap()
        XCTAssertTrue(app.staticTexts["这张截图已整理过"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testCaptureShowcasePages() throws {
        // Use only a dedicated simulator seeded with DeveloperSupport/Q8/ImportExample.png.
        let name = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? ""
        try XCTSkipUnless(name.hasPrefix("泡泡待办 - 展示"), "Requires the Q8 fixture simulator")
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()

        let startButton = app.buttons["开始整理"]
        if startButton.waitForExistence(timeout: 3) {
            capture("01-欢迎页")
            startButton.tap()
        }

        XCTAssertTrue(app.staticTexts["泡泡待办"].waitForExistence(timeout: 5))
        capture("02-单时间轴首页")

        let manualButton = app.buttons["手动新建一条"]
        if manualButton.waitForExistence(timeout: 2) {
            manualButton.tap()
            XCTAssertTrue(app.staticTexts["新建待办"].waitForExistence(timeout: 3))
            capture("03-手动新建待办")
            app.buttons["取消"].tap()
        }

        app.buttons["设置"].tap()
        XCTAssertTrue(app.staticTexts["设置"].waitForExistence(timeout: 3))
        capture("04-设置与本地模型")

        let shortcutGuideButton = app.buttons["查看快捷指令完整流程"]
        XCTAssertTrue(shortcutGuideButton.waitForExistence(timeout: 3))
        shortcutGuideButton.tap()
        XCTAssertTrue(app.staticTexts["快捷指令自动整理"].waitForExistence(timeout: 3))
        capture("05-快捷指令完整流程")
        app.buttons["返回"].firstMatch.tap()

        app.buttons["完成"].tap()

        app.buttons["从聊天截图生成"].tap()
        XCTAssertTrue(app.staticTexts["选择截图"].waitForExistence(timeout: 3))
        capture("06-选择截图")

        app.buttons["从照片中选择"].tap()
        let privacyBannerClose = app.buttons["关闭"]
        if privacyBannerClose.waitForExistence(timeout: 3) {
            privacyBannerClose.tap()
        }

        let firstPhoto = app.images.matching(identifier: "PXGGridLayout-Info").firstMatch
        XCTAssertTrue(firstPhoto.waitForExistence(timeout: 5))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.16, dy: 0.25)).tap()

        XCTAssertTrue(app.staticTexts["预览截图"].waitForExistence(timeout: 6))
        capture("07-截图预览")

        app.buttons["时间"].tap()
        let anchor = app.switches["我能确认对话时间"]
        XCTAssertTrue(anchor.waitForExistence(timeout: 4))
        anchor.tap()
        XCTAssertTrue(app.staticTexts["最后一条消息"].waitForExistence(timeout: 3))
        capture("08-相对日期辅助设置")
        app.buttons["完成"].tap()

        app.buttons["开始识别"].tap()
        capture("09-设备端识别")

        XCTAssertTrue(app.staticTexts["确认待办"].waitForExistence(timeout: 90))
        XCTAssertTrue(app.staticTexts["领取参会证"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["归还蓝牙音箱"].exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '19:45'")).firstMatch.exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '12:15'")).firstMatch.exists)
        capture("10-识别结果确认")

        let firstEdit = app.buttons["编辑"].firstMatch
        if firstEdit.waitForExistence(timeout: 3) {
            firstEdit.tap()
            XCTAssertTrue(app.staticTexts["编辑待办"].waitForExistence(timeout: 3))
            capture("11-识别结果编辑")
            app.buttons["取消"].tap()
        }

        let saveButton = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '保存 '")).firstMatch
        XCTAssertTrue(saveButton.waitForExistence(timeout: 3))
        saveButton.tap()
        XCTAssertTrue(app.staticTexts["泡泡待办"].waitForExistence(timeout: 6))
        capture("12-已生成时间轴")
    }

    @MainActor
    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

// Real downloads and real inference. Only the dedicated disposable simulator may run these.
@MainActor
final class Q8FirstLaunchTests: XCTestCase {
    private let app = XCUIApplication()

    private func launch(_ extra: [String] = []) throws {
        continueAfterFailure = false
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("泡泡待办 - 正式版") == true)
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"] + extra
        app.launch()
    }

    private func expect(_ e: XCUIElement, _ seconds: Double = 8) {
        XCTAssertTrue(e.waitForExistence(timeout: seconds), "Missing \(e)")
    }

    private func capture(_ label: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = label
        a.lifetime = .keepAlways
        add(a)
    }

    // Run each of these on a separate fresh simulator, then run testOfflineJourney.
    func testBothMirrorsFail() throws {
        try launch(["-Q8MissingPrimary", "-Q8MissingBackup"])
        let start = app.buttons["setup.install"]
        expect(start, 20)
        start.tap()
        let error = app.staticTexts["setup.message"]
        expect(error, 180)
        XCTAssertTrue(error.label.contains("魔搭与 Hugging Face"))
        XCTAssertEqual(start.label, "重试")
        XCTAssertFalse(app.buttons["从聊天截图生成"].exists)
        capture("07-双源失败")
        app.buttons["清除未完成的下载"].tap()
        app.buttons["清除下载"].tap()
        expect(start)
        XCTAssertEqual(start.label, "下载并开始使用")
    }

    // Stop both public transfers after the first percent. Full installs have separate tests.
    func testPublicDownloadStartsAndSwitches() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] == "泡泡待办 - 正式版公网抽查")
        for fallback in [false, true] {
            try launch(fallback ? ["-Q8MissingPrimary"] : [])
            let button = app.buttons["setup.install"]
            let source = app.staticTexts["setup.provider"]
            let progress = app.staticTexts["setup.progress"]
            expect(button, 15)
            XCTAssertTrue(source.label.hasPrefix("首选魔搭"))
            if !fallback { capture("01-首次打开") }
            button.tap()
            let started = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "exists == true AND label != %@ AND label != %@", "0%", ""),
                object: progress)
            XCTAssertEqual(XCTWaiter().wait(for: [started], timeout: 180), .completed)
            XCTAssertEqual(source.label.contains("已自动切换至 Hugging Face"), fallback)
            print("PROVIDER", source.label, progress.label)
            capture(fallback ? "03-自动切换" : "02-魔搭下载")
            app.buttons["setup.pause"].tap()
            expect(button, 15)
            XCTAssertEqual(button.label, "继续下载")
            app.buttons["清除未完成的下载"].tap()
            app.buttons["清除下载"].tap()
            expect(button)
            XCTAssertEqual(button.label, "下载并开始使用")
            app.terminate()
        }
    }

    func testOnlineModelScope() throws { try installOnline(simulateMissingPrimary: false) }
    func testOnlineFailover() throws { try installOnline(simulateMissingPrimary: true) }

    private func installOnline(simulateMissingPrimary: Bool) throws {
        // Full public downloads are opt-in, even on the local integration test devices.
        let name = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? ""
        let suffix = simulateMissingPrimary ? "公网备用" : "公网主站"
        try XCTSkipUnless(name.hasPrefix("泡泡待办 - 正式版" + suffix))
        try launch(simulateMissingPrimary ? ["-Q8MissingPrimary"] : [])
        let start = app.buttons["setup.install"]
        let source = app.staticTexts["setup.provider"]
        let pause = app.buttons["setup.pause"]
        let timeline = app.buttons["从聊天截图生成"]
        expect(start, 18)
        XCTAssertFalse(timeline.exists)
        XCTAssertTrue(source.label.hasPrefix("首选魔搭"))
        capture("01-默认魔搭")
        start.tap()
        if simulateMissingPrimary {
            let switched = NSPredicate(format: "label CONTAINS %@", "已自动切换至 Hugging Face")
            let exp = XCTNSPredicateExpectation(predicate: switched, object: source)
            XCTAssertEqual(XCTWaiter().wait(for: [exp], timeout: 90), .completed)
        }
        expect(pause, 25)
        let progress = app.staticTexts["setup.progress"]
        let moving = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@ AND label != %@", "0%", ""), object: progress)
        XCTAssertEqual(XCTWaiter().wait(for: [moving], timeout: 130), .completed)
        print("SOURCE",source.label,progress.label)
        if !simulateMissingPrimary { XCTAssertTrue(source.label.hasPrefix("首选魔搭")) }
        capture("02-正在下载")
        if simulateMissingPrimary {
            pause.tap()
            expect(start, 15)
            XCTAssertEqual(start.label, "继续下载")
            app.terminate()
            app.launch()
            expect(start, 15)
            XCTAssertTrue(source.label.contains("已自动切换至 Hugging Face"))
            capture("03-重启保留备用源")
            start.tap()
            expect(pause, 20)
            XCUIDevice.shared.press(.home)
            Thread.sleep(forTimeInterval: 3)
            app.activate()
        }
        let deadline = Date().addingTimeInterval(1800)
        var sawVision = false
        while !timeline.exists && Date() < deadline {
            if app.staticTexts["setup.message"].exists {
                capture("90-下载错误")
                XCTFail(app.staticTexts["setup.message"].label)
                return
            }
            if !sawVision && app.staticTexts["2 / 2   视觉模型"].exists && pause.exists {
                sawVision = true
                print("VISION",source.label,progress.label)
                capture("04-视觉组件")
                XCTAssertEqual(source.label.contains("已自动切换"), simulateMissingPrimary)
            }
            Thread.sleep(forTimeInterval: 1.5)
        }
        expect(timeline)
        capture("05-进入时间轴")
        app.buttons["设置"].tap()
        expect(app.staticTexts["已安装"])
        capture("06-模型已安装")
        app.buttons["完成"].tap()
    }

    func testInstall() throws {
        try launch(["-Q8LocalFixture"])
        let start = app.buttons["setup.install"]
        expect(start)
        XCTAssertFalse(app.buttons["从聊天截图生成"].exists)
        capture("01-首次启动")
        start.tap()
        let pause = app.buttons["setup.pause"]
        expect(pause, 15)
        Thread.sleep(forTimeInterval: 2.0)
        capture("02-下载进度")
        pause.tap()
        expect(start)
        XCTAssertEqual(start.label, "继续下载")
        capture("03-已暂停")
        app.terminate()
        app.launch()
        expect(start)
        XCTAssertEqual(start.label, "继续下载")
        start.tap()
        expect(pause, 20)
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 4)
        app.activate()
        capture("04-后台返回")
        expect(app.buttons["从聊天截图生成"], 150)
        capture("05-进入时间轴")
        app.buttons["设置"].tap()
        expect(app.staticTexts["已安装"])
        capture("06-模型已安装")
        app.buttons["完成"].tap()
    }

    func testOfflineJourney() throws {
        try launch()
        let spring = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        func tap(_ e: XCUIElement) { expect(e); e.tap() }
        func album() {
            tap(app.buttons["从聊天截图生成"])
            tap(app.buttons["从照片中选择"])
            let photo = app.images.matching(identifier: "PXGGridLayout-Info").firstMatch
            expect(photo, 12)
            let close = app.buttons["关闭"]
            if close.exists && close.frame.minY < app.frame.height * 0.4 { close.tap() }
            Thread.sleep(forTimeInterval: 0.6)
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.16, dy: 0.25)).tap()
            expect(app.staticTexts["预览截图"])
        }
        func checkSaved() {
            expect(app.buttons["从聊天截图生成"], 12)
            let entries = app.buttons.matching(identifier: "todoReviewed")
            XCTAssertEqual(entries.count, 2)
            let labels = entries.allElementsBoundByIndex.map(\.label).joined(separator: " | ")
            print("PERSISTED", labels)
            for word in ["领取参会证", "09:30", "A1", "归还蓝牙音箱", "19:45"] {
                XCTAssertTrue(labels.contains(word))
            }
            XCTAssertFalse(labels.contains("12:15"))
        }
        expect(app.buttons["从聊天截图生成"])
        XCTAssertFalse(app.buttons["setup.install"].exists)
        album()
        tap(app.buttons["时间"])
        let toggle = app.switches["我能确认对话时间"]
        expect(toggle)
        if (toggle.value as? String) != "1" { toggle.tap() }
        expect(app.staticTexts["最后一条消息"])
        tap(app.buttons["完成"])
        capture("07-确认时间")
        tap(app.buttons["开始识别"])
        expect(app.staticTexts["确认待办"], 120)
        expect(app.staticTexts["领取参会证"])
        expect(app.staticTexts["归还蓝牙音箱"])
        let visible = app.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " · ")
        print("PREDICTION", visible)
        XCTAssertTrue(visible.contains("19:45") && visible.contains("09:30"))
        XCTAssertFalse(visible.contains("12:15"))
        capture("08-模型识别")
        tap(app.buttons["编辑"].firstMatch)
        let note = try XCTUnwrap(app.textViews.allElementsBoundByIndex.last)
        tap(note)
        note.typeText("A1")
        tap(app.buttons["完成"].firstMatch)
        expect(app.staticTexts["A1"])
        capture("09-补充备注")
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH '保存 2 条'")).firstMatch)
        let notice = spring.alerts.firstMatch
        if notice.waitForExistence(timeout: 3) {
            for text in ["允许", "Allow"] where notice.buttons[text].exists {
                notice.buttons[text].tap()
                break
            }
        }
        checkSaved()
        app.terminate()
        app.launch()
        checkSaved()
        capture("10-离线重启")
        album()
        tap(app.buttons["开始识别"])
        expect(app.staticTexts["这张截图已整理过"])
        capture("11-重复导入")
        tap(app.buttons["查看单时间轴"])
        checkSaved()
    }

    // Run with --fail-once --corrupt-once after the offline journey.
    func testRepairAndRollback() throws {
        try launch(["-Q8LocalFixture"])
        let settings = app.buttons["设置"]
        expect(settings)
        settings.tap()
        let manage = app.buttons["settings.model"]
        expect(manage)
        if !manage.isHittable { app.swipeUp() }
        manage.tap()
        let install = app.buttons["setup.install"]
        expect(install)
        install.tap()
        let confirm = app.buttons["开始下载"]
        expect(confirm)
        confirm.tap()
        let failure = app.staticTexts["setup.message"]
        expect(failure, 24)
        XCTAssertTrue(failure.label.contains("503"))
        capture("12-服务错误")
        install.tap()
        let corrupt = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '校验失败'")).firstMatch
        expect(corrupt, 24)
        capture("13-拒绝损坏文件")
        install.tap()
        let rollback = app.buttons["setup.rollback"]
        expect(rollback, 120)
        if !rollback.isHittable { app.swipeUp() }
        capture("14-可回退")
        rollback.tap()
        expect(app.buttons["恢复"])
        app.buttons["恢复"].tap()
        expect(app.staticTexts["已安装 · 可离线使用"], 40)
        capture("15-恢复上一份")
        let clean = app.buttons["setup.clean"]
        if !clean.isHittable { app.swipeUp() }
        clean.tap()
        expect(app.buttons["删除备份"])
        app.buttons["删除备份"].tap()
        XCTAssertTrue(clean.waitForNonExistence(timeout: 10))
        app.terminate()
        app.launch()
        expect(app.buttons["从聊天截图生成"])
        XCTAssertEqual(app.buttons.matching(identifier: "todoReviewed").count, 2)
    }
}
