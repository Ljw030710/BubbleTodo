import AppIntents
import Foundation

struct OrganizeChatScreenshotIntent: AppIntent {
    static var title: LocalizedStringResource = "整理聊天截图"
    static var description = IntentDescription(
        "接收一张聊天截图，在泡泡待办中完成本地识别并自动保存到单时间轴。",
        categoryName: "截图待办",
        searchKeywords: ["聊天", "截图", "待办", "自动保存"]
    )
    static var openAppWhenRun = true

    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { .foreground(.immediate) }

    @Parameter(
        title: "聊天截图",
        description: "通常连接快捷指令上一步“获取最新截图”的结果。",
        supportedTypeIdentifiers: ["public.image"],
        inputConnectionBehavior: .connectToPreviousIntentResult
    )
    var screenshot: IntentFile

    static var parameterSummary: some ParameterSummary {
        Summary("整理并自动保存 \(\.$screenshot)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        try await ShortcutImportStore.shared.enqueue(
            imageData: screenshot.data,
            originalFilename: screenshot.filename
        )

        return .result(
            dialog: "正在打开泡泡待办；截图会在本机识别并自动保存。"
        )
    }
}

struct BubbleTodoAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OrganizeChatScreenshotIntent(),
            phrases: [
                "用 \(.applicationName) 整理聊天截图",
                "让 \(.applicationName) 自动保存截图待办",
                "\(.applicationName) 识别最新聊天截图"
            ],
            shortTitle: "整理聊天截图",
            systemImageName: "photo.badge.plus"
        )
    }

    static var shortcutTileColor: ShortcutTileColor = .yellow
}
