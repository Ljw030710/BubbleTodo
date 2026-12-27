import AppIntents
import Foundation

struct OrganizeChatScreenshotIntent: AppIntent {
    static let title: LocalizedStringResource = "整理聊天截图"
    static let description = IntentDescription(
        "在泡泡待办中预览一张聊天截图，识别后请确认并保存。",
        categoryName: "截图待办",
        searchKeywords: ["聊天", "截图", "待办", "整理"]
    )
    static let openAppWhenRun = true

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
        Summary("整理 \(\.$screenshot)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let receipt = Q8Store.installation, (try? receipt.active.stamp()) == receipt.dates else {
            return .result(dialog: "请先在泡泡待办中下载并启用本地模型，然后重新运行快捷指令。")
        }
        try await ShortcutImportStore.shared.enqueue(
            imageData: screenshot.data,
            originalFilename: screenshot.filename
        )

        return .result(
            dialog: "正在打开泡泡待办，请核对截图时间。"
        )
    }
}

struct BubbleTodoAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OrganizeChatScreenshotIntent(),
            phrases: [
                "用 \(.applicationName) 整理聊天截图",
                "让 \(.applicationName) 整理截图待办",
                "\(.applicationName) 识别最新聊天截图"
            ],
            shortTitle: "整理聊天截图",
            systemImageName: "photo.badge.plus"
        )
    }

    static let shortcutTileColor: ShortcutTileColor = .yellow
}
