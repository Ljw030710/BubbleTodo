import AppIntents
import SwiftUI

struct ShortcutGuideView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            guideHeader

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    intro
                    flowOverview
                    shortcutRecipe
                    appResult
                    safetyNote
                }
                .frame(maxWidth: 620, alignment: .leading)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, BubbleLayout.pagePadding)
                .padding(.top, 12)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
        .bubblePage()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 8) {
                ShortcutsLink()
                    .shortcutsLinkStyle(.automaticOutline)
                    .frame(maxWidth: .infinity)

                Text("在快捷指令中搜索“整理聊天截图”")
                    .font(.caption)
                    .foregroundStyle(Color.bubbleMuted)
            }
            .padding(.horizontal, BubbleLayout.pagePadding)
            .padding(.top, 10)
            .padding(.bottom, 12)
            .background(Color.brandCream.opacity(0.97))
        }
    }

    private var guideHeader: some View {
        ZStack {
            Text("快捷指令自动整理")
                .font(.headline.weight(.bold))

            HStack {
                BubbleTopButton(title: "返回", icon: "chevron.left") { dismiss() }
                Spacer()
            }
        }
        .padding(.horizontal, BubbleLayout.pagePadding)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 9) {
            BubblePill(text: "本机识别", color: .successGreen.opacity(0.22))
            Text("一条捷径，聊天约定轻松进时间轴")
                .font(.system(.title, design: .rounded, weight: .bold))
            Text("快捷指令负责拿到最新截图；泡泡待办负责本机识别和整理，识别不完整时会请你确认。")
                .font(.body)
                .foregroundStyle(Color.bubbleMuted)
                .lineSpacing(4)
        }
    }

    private var flowOverview: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("完整运行流程")

            flowStep(
                number: "1",
                symbol: "photo.stack.fill",
                color: .accentCyan,
                title: "获取最新截图",
                detail: "由快捷指令读取照片图库中最新的一张聊天截图。"
            )
            flowConnector
            flowStep(
                number: "2",
                symbol: "wand.and.stars",
                color: .accentPurple,
                title: "调用泡泡待办",
                detail: "“整理聊天截图”动作接收上一步图片并自动打开 App。"
            )
            flowConnector
            flowStep(
                number: "3",
                symbol: "checkmark.circle.fill",
                color: .successGreen,
                title: "识别并整理",
                detail: "本机完成识别；模型结果可靠时自动保存，降级草稿会请你确认后再入库。"
            )
        }
    }

    private var shortcutRecipe: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("快捷指令中的动作顺序")

            actionCard(
                index: "动作 1",
                title: "获取最新截图",
                subtitle: "输出：1 张图片",
                symbol: "photo.on.rectangle.angled"
            )
            actionCard(
                index: "动作 2",
                title: "泡泡待办 · 整理聊天截图",
                subtitle: "输入：动作 1 的图片",
                symbol: "arrow.down.app.fill"
            )

            Text("两个动作上下相连即可，不需要复制文件、填写文字或连接服务器。")
                .font(.footnote)
                .foregroundStyle(Color.bubbleMuted)
                .lineSpacing(3)
        }
        .brandCard()
    }

    private var appResult: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("运行后在 App 中看到")

            HStack(spacing: 8) {
                statusPill("读取文字", color: .accentCyan.opacity(0.72))
                statusPill("理解约定", color: .brandYellow, foreground: .bubbleOnYellow)
                statusPill("确认保存", color: .successGreen.opacity(0.30))
            }

            HStack(spacing: 12) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title)
                    .foregroundStyle(Color.successGreen)
                VStack(alignment: .leading, spacing: 3) {
                    Text("确认后进入时间轴")
                        .font(.headline)
                    Text("降级识别会展示候选草稿供你核对；接入本地模型后可直接自动保存。")
                        .font(.subheadline)
                        .foregroundStyle(Color.bubbleMuted)
                }
            }
            .brandCard(padding: 14)
        }
    }

    private var safetyNote: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "lock.shield.fill")
                .foregroundStyle(Color.successGreen)
            Text("截图只会短暂保存在 App 自己的本地目录。读取完成后立即删除交接副本；没有识别到有效事项时不会写入空待办。")
                .font(.footnote)
                .foregroundStyle(Color.bubbleMuted)
                .lineSpacing(3)
        }
        .padding(14)
        .background(Color.accentCyan.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.title3.weight(.bold))
            .foregroundStyle(Color.bubbleInk)
    }

    private func flowStep(
        number: String,
        symbol: String,
        color: Color,
        title: String,
        detail: String
    ) -> some View {
        HStack(alignment: .top, spacing: 13) {
            ZStack {
                Circle().fill(color.opacity(0.22))
                Image(systemName: symbol)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(color)
            }
            .frame(width: 46, height: 46)
            .overlay(alignment: .topLeading) {
                Text(number)
                    .font(.caption2.weight(.black))
                    .foregroundStyle(Color.bubbleOnYellow)
                    .frame(width: 20, height: 20)
                    .background(Color.brandYellow, in: Circle())
                    .offset(x: -5, y: -5)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(Color.bubbleMuted)
                    .lineSpacing(3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .brandCard(padding: 14)
    }

    private var flowConnector: some View {
        Image(systemName: "arrow.down")
            .font(.caption.weight(.black))
            .foregroundStyle(Color.brandOrange)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }

    private func actionCard(index: String, title: String, subtitle: String, symbol: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.accentPurple)
                .frame(width: 38, height: 38)
                .background(Color.accentPurple.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 3) {
                Text(index)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.bubbleMuted)
                Text(title)
                    .font(.subheadline.weight(.bold))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(Color.bubbleMuted)
            }
            Spacer()
        }
        .padding(12)
        .background(Color.brandCream.opacity(0.42), in: RoundedRectangle(cornerRadius: 14))
    }

    private func statusPill(_ title: String, color: Color, foreground: Color = .bubbleInk) -> some View {
        Text(title)
            .font(.caption2.weight(.bold))
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(color, in: Capsule())
    }
}
