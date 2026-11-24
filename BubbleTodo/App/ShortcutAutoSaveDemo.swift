#if DEBUG
import SwiftUI
import UIKit

enum ShortcutAutoSaveDemo {
    static let launchArgument = "-demo-shortcut-auto-save"
    static let modelOutputArgument = "-demo-model-output"

    static var isEnabled: Bool {
        ProcessInfo.processInfo.arguments.contains(launchArgument)
    }

    static var simulatedModelOutputJSON: String? {
        guard ProcessInfo.processInfo.arguments.contains(modelOutputArgument) else {
            return nil
        }
        return #"{"items":[{"title":"先把评审材料发群里","date":null,"time":null,"note":"7月21日下午两点半，会议室改到B302"}]}"#
    }

    @MainActor
    static func makeScreenshotData() -> Data? {
        let renderer = ImageRenderer(
            content: DemoChatScreenshotContent()
                .environment(\.colorScheme, .light)
                .frame(width: 390, height: 740)
        )
        renderer.scale = 3
        return renderer.uiImage?.pngData()
    }
}

struct ShortcutDemoSourceView: View {
    let isStarting: Bool
    let start: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    BubblePill(text: "第 1 步 · 手机截图", color: .accentCyan.opacity(0.65))
                    Text("聊天截图准备完成")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    Text("下面是本次交给快捷指令的聊天画面。")
                        .font(.body)
                        .foregroundStyle(Color.bubbleMuted)
                }

                DemoChatScreenshotContent()
                    .environment(\.colorScheme, .light)
                    .frame(height: 540)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .stroke(Color.bubbleInk.opacity(0.10), lineWidth: 1)
                    }
                    .shadow(color: Color.bubbleInk.opacity(0.10), radius: 12, y: 6)

                Label("已用 iPhone 截图保存到“照片”", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.successGreen)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .brandCard(padding: 13)

                Button(action: start) {
                    if isStarting {
                        ProgressView()
                            .tint(Color.bubbleInk)
                    } else {
                        Label("运行“聊天截图转待办”快捷指令", systemImage: "bolt.fill")
                    }
                }
                .buttonStyle(PrimaryActionButtonStyle())
                .disabled(isStarting)

                Text("此入口只用于 Debug 展示；识别结果仍来自当前真实 OCR 降级流程。")
                    .font(.caption)
                    .foregroundStyle(Color.bubbleMuted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, BubbleLayout.pagePadding)
            .padding(.top, 18)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .bubblePage()
        .toolbar(.hidden, for: .navigationBar)
    }
}

private struct DemoChatScreenshotContent: View {
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "chevron.left")
                    .font(.headline.weight(.bold))

                ZStack {
                    Circle().fill(Color.accentPurple.opacity(0.72))
                    Text("项")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                }
                .frame(width: 34, height: 34)

                VStack(alignment: .leading, spacing: 1) {
                    Text("产品项目群")
                        .font(.headline)
                    Text("4 人")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Image(systemName: "ellipsis")
                    .font(.headline.weight(.bold))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color.white.opacity(0.94))

            Divider()

            VStack(spacing: 12) {
                Text("2026年7月19日 10:15")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)

                DemoChatBubble(
                    text: "7月21日下午两点半，先把评审材料发群里。",
                    isOutgoing: false
                )
                DemoChatBubble(
                    text: "收到，我14:30发材料，15:00参加产品评审。",
                    isOutgoing: true
                )
                DemoChatBubble(
                    text: "会议室改到B302，别忘了带上新版方案。",
                    isOutgoing: false
                )
                DemoChatBubble(
                    text: "好的，已经记下了。",
                    isOutgoing: true
                )

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack(spacing: 10) {
                Image(systemName: "plus.circle.fill")
                    .foregroundStyle(Color.accentPurple)
                Text("输入消息")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                Image(systemName: "mic.fill")
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .frame(height: 48)
            .background(Color.white, in: Capsule())
            .padding(12)
        }
        .foregroundStyle(Color.bubbleInk)
        .background(Color(red: 0.94, green: 0.95, blue: 0.96))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("产品项目群聊天截图")
    }
}

private struct DemoChatBubble: View {
    let text: String
    let isOutgoing: Bool

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if isOutgoing { Spacer(minLength: 54) }

            if !isOutgoing {
                Circle()
                    .fill(Color.accentCyan)
                    .frame(width: 30, height: 30)
                    .overlay {
                        Text("林")
                            .font(.caption2.weight(.bold))
                    }
            }

            Text(text)
                .font(.system(size: 15, weight: .medium))
                .lineSpacing(3)
                .padding(.horizontal, 13)
                .padding(.vertical, 10)
                .background(
                    isOutgoing ? Color(red: 0.72, green: 0.94, blue: 0.60) : Color.white,
                    in: RoundedRectangle(cornerRadius: 15, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .stroke(Color.black.opacity(0.04), lineWidth: 1)
                }

            if isOutgoing {
                Circle()
                    .fill(Color.brandYellow)
                    .frame(width: 30, height: 30)
                    .overlay {
                        Text("我")
                            .font(.caption2.weight(.bold))
                    }
            }

            if !isOutgoing { Spacer(minLength: 54) }
        }
        .frame(maxWidth: .infinity)
    }
}
#endif
