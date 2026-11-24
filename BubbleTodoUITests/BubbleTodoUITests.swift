import XCTest

final class BubbleTodoUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testLaunchReachesTimeline() throws {
        let app = XCUIApplication()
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
            "-uiUserInterfaceStyle", "Dark",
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
    func testShortcutGuideIsReachable() throws {
        let app = XCUIApplication()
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
    func testModelShortcutAutoSaveReviewFlagAndUndo() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demo-shortcut-auto-save", "-demo-model-output", "-test-import-reliability",
                               "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launchEnvironment["BUBBLE_DEMO_QUEUE"] = UUID().uuidString
        app.launch()

        let run = app.buttons["运行“聊天截图转待办”快捷指令"]
        XCTAssertTrue(run.waitForExistence(timeout: 5))
        run.tap()

        XCTAssertTrue(app.staticTexts["已自动保存 1 条待办"].waitForExistence(timeout: 20))
        app.buttons["查看单时间轴"].tap()

        let reviewCard = app.buttons.matching(identifier: "todoNeedsReview").firstMatch
        XCTAssertTrue(reviewCard.waitForExistence(timeout: 5))
        reviewCard.tap()
        let reviewToggle = app.switches.matching(identifier: "needsReviewToggle").firstMatch
        if !reviewToggle.isHittable { app.swipeUp() }
        XCTAssertTrue(reviewToggle.waitForExistence(timeout: 5))
        reviewToggle.tap()
        app.buttons["完成"].tap()
        XCTAssertTrue(app.buttons.matching(identifier: "todoReviewed").firstMatch.waitForExistence(timeout: 5))

        app.buttons["再次导入演示截图"].tap()
        XCTAssertTrue(app.staticTexts["这张截图已整理过"].waitForExistence(timeout: 5))
        app.buttons["仍然重新识别（会新增待办）"].tap()
        XCTAssertTrue(app.staticTexts["已自动保存 1 条待办"].waitForExistence(timeout: 20))
        let undo = app.buttons["撤销本次导入"]
        if !undo.isHittable { app.swipeUp() }
        undo.tap()
        app.buttons.matching(identifier: "confirmUndoImport").firstMatch.tap()
        XCTAssertTrue(app.staticTexts["已撤销本次导入"].waitForExistence(timeout: 5))
        app.buttons["返回单时间轴"].tap()
    }

    @MainActor
    func testCaptureShowcasePages() throws {
        let app = XCUIApplication()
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

        app.buttons["更多"].tap()
        XCTAssertTrue(app.staticTexts["对话日期"].waitForExistence(timeout: 3))
        capture("08-相对日期辅助设置")
        app.buttons["完成"].tap()

        app.buttons["开始识别"].tap()
        capture("09-设备端识别")

        XCTAssertTrue(app.staticTexts["确认待办"].waitForExistence(timeout: 12))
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
