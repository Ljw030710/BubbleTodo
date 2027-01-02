import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var items: [TodoItem]
    @Query private var importReceipts: [ImportReceipt]
    @AppStorage("showCompletedItems") private var showCompletedItems = true
    @AppStorage("hasCompletedScheduleOnboardingV2") private var hasCompletedOnboarding = true
    @AppStorage(ReminderScheduler.leadMinutesStorageKey) private var reminderLeadMinutes = ReminderScheduler.defaultLeadMinutes
    @ObservedObject private var delivery = Q8Delivery.shared
    @State private var managingModel = false
    @State private var showingClearConfirmation = false
    @State private var showingShortcutGuide = false
    @State private var isClearing = false
    @State private var persistenceError: String?

    var body: some View {
        VStack(spacing: 0) {
            settingsHeader

            ScrollView {
                VStack(spacing: 18) {
                    settingsCard(title: "本地处理与隐私") {
                        settingsLabel("截图、OCR 和模型推理均在本机完成", icon: "lock.shield.fill", color: .successGreen)
                        divider
                        settingsLabel("不连接系统日历", icon: "calendar.badge.minus", color: .accentCyan)
                        divider
                        settingsLabel("无需注册账号，下载模型后可离线使用", icon: "person.crop.circle.badge.xmark", color: .accentPurple)
                    }

                    settingsCard(title: "快捷指令") {
                        settingsLabel(
                            "入口已安装：整理聊天截图",
                            icon: "checkmark.circle.fill",
                            color: .successGreen
                        )
                        divider
                        settingsLabel(
                            "快捷指令传入截图后，请核对时间和待办再保存",
                            icon: "bolt.fill",
                            color: .brandOrange
                        )
                        divider
                        Button {
                            showingShortcutGuide = true
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "square.stack.3d.up.fill")
                                    .foregroundStyle(Color.brandAccent)
                                Text("查看快捷指令完整流程")
                                    .font(.subheadline.weight(.bold))
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                            }
                            .foregroundStyle(Color.bubbleInk)
                            .frame(minHeight: 38)
                        }
                        .buttonStyle(.plain)
                    }

                    settingsCard(title: "本地模型") {
                        settingValue(title: "模型状态", value: delivery.current == nil ? "未安装" : "已安装")
                        if let slot = delivery.current {
                            Text("\(slot.package.label) · \(Q8Store.size(slot.package.total))")
                                .font(.footnote).foregroundStyle(Color.bubbleMuted)
                        }
                        Text("本机识别，保存前请逐条确认。")
                            .font(.footnote).foregroundStyle(Color.bubbleMuted)
                        divider
                        Button {
                            managingModel = true
                        } label: {
                            HStack {
                                Text(delivery.busy ? "查看下载进度" : "管理本地模型")
                                Spacer()
                                Image(systemName: "chevron.right")
                            }
                            .font(.subheadline.bold()).frame(minHeight: 38)
                        }.accessibilityIdentifier("settings.model")
                    }

                    settingsCard(title: "时间轴与提醒") {
                        Toggle("显示已完成项目", isOn: $showCompletedItems)
                            .tint(.successGreen)
                        divider
                        HStack {
                            Text("提前提醒时间")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Picker("提前提醒时间", selection: $reminderLeadMinutes) {
                                Text("准时").tag(0)
                                Text("提前 5 分钟").tag(5)
                                Text("提前 15 分钟").tag(15)
                                Text("提前 30 分钟").tag(30)
                            }
                            .tint(.brandAccent)
                        }
                        .frame(minHeight: 34)
                        Text("仅对设置了日期或时间的未完成待办生效；首次设置时间时会请求系统通知权限。")
                            .font(.footnote)
                            .foregroundStyle(Color.bubbleMuted)
                            .lineSpacing(3)
                        divider
                        settingValue(title: "本地待办数量", value: "\(items.count)")
                    }

                    settingsCard(title: "帮助") {
                        Button {
                            hasCompletedOnboarding = false
                            dismiss()
                        } label: {
                            HStack {
                                Text("重新查看欢迎页")
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                            }
                            .foregroundStyle(Color.bubbleInk)
                            .frame(minHeight: 36)
                        }
                        .buttonStyle(.plain)
                    }

                    Button("清除全部本地待办", role: .destructive) {
                        showingClearConfirmation = true
                    }
                    .font(.body.weight(.bold))
                    .foregroundStyle(Color.bubbleDanger)
                    .frame(minHeight: 48)
                    .disabled(items.isEmpty || isClearing)

                    Text("泡泡待办 · \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                        .font(.footnote)
                        .foregroundStyle(Color.bubbleMuted)
                        .padding(.bottom, 12)
                }
                .frame(maxWidth: 600)
                .frame(maxWidth: .infinity)
                .padding(BubbleLayout.pagePadding)
            }
            .scrollIndicators(.hidden)
        }
        .bubblePage()
        .onChange(of: reminderLeadMinutes) { _, newValue in
            ReminderScheduler.rescheduleAll(items, leadMinutes: newValue)
        }
        .fullScreenCover(isPresented: $showingShortcutGuide) {
            ShortcutGuideView()
        }
        .sheet(isPresented: $managingModel) {
            Q8SetupView(model: delivery, management: true)
        }
        .confirmationDialog("清除所有本地待办？", isPresented: $showingClearConfirmation) {
            Button("清除", role: .destructive) { clearAllItems() }
                .disabled(isClearing)
            Button("取消", role: .cancel) {}
        } message: {
            Text("这项操作不能撤销；不会影响照片图库中的原始截图。")
        }
        .alert("无法清除本地待办", isPresented: Binding(
            get: { persistenceError != nil },
            set: { if !$0 { persistenceError = nil } }
        )) {
            Button("好", role: .cancel) { persistenceError = nil }
        } message: {
            Text(persistenceError ?? "本次更改没有保存，请重试。")
        }
    }

    private var settingsHeader: some View {
        ZStack {
            Text("设置")
                .font(.headline.weight(.bold))
            HStack {
                Spacer()
                BubbleTopButton(title: "完成") { dismiss() }
                    .disabled(isClearing)
            }
        }
        .bubbleTopBar()
        .padding(.horizontal, BubbleLayout.pagePadding)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private func settingsCard<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(Color.bubbleMuted)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .brandCard()
    }

    private func settingsLabel(_ title: String, icon: String, color: Color) -> some View {
        Label {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.bubbleInk)
        } icon: {
            Image(systemName: icon)
                .foregroundStyle(color)
        }
        .frame(minHeight: 34)
    }

    private func settingValue(title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.subheadline.weight(.semibold))
            Spacer()
            Text(value)
                .font(.subheadline)
                .foregroundStyle(Color.bubbleMuted)
                .multilineTextAlignment(.trailing)
        }
        .frame(minHeight: 34)
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.bubbleLine.opacity(0.5))
            .frame(height: 1)
    }

    private func clearAllItems() {
        guard !isClearing else { return }
        isClearing = true
        persistenceError = nil

        let deletedIDs = items.map(\.id)
        for item in items {
            modelContext.delete(item)
        }
        for receipt in importReceipts { modelContext.delete(receipt) }

        do {
            try modelContext.save()
            ReminderScheduler.cancel(ids: deletedIDs)
        } catch {
            modelContext.rollback()
            persistenceError = "本次清除没有保存，请重试。\n\(error.localizedDescription)"
        }

        isClearing = false
    }
}
