#if os(iOS)
import SwiftUI
import os

struct Q8SetupView: View {
    @ObservedObject var model: Q8Delivery
    var management = false
    @Environment(\.dismiss) private var dismiss
    @State private var changeSource = false
    @State private var confirmInstall = false
    @State private var confirmRollback = false
    @State private var confirmDiscard = false
    @State private var confirmClean = false

    private var title: String {
        switch model.phase {
        case .boot: "正在检查模型"
        case .preparing: "正在准备下载"
        case .fetching: "正在下载本地模型"
        case .pausing: "正在暂停"
        case .paused: "下载已暂停"
        case .verifying: "正在校验模型"
        case .loading: "正在初始化模型"
        case .failed: "模型准备未完成"
        case .ready: "本地模型已就绪"
        case .waiting: "为泡泡准备 AI 能力"
        }
    }

    private var buttonText: String {
        switch model.phase {
        case .paused: "继续下载"
        case .failed: "重试"
        case .ready: model.offer == nil ? "重新下载模型" : "下载模型更新"
        default: "下载并开始使用"
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    ScheduleBrandMark()
                    Spacer()
                    if management { BubbleTopButton(title: "完成") { dismiss() } }
                }
                if !management {
                    ScheduleWelcomeIllustration()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, -6)
                }
                Text(title)
                    .font(.title.bold())
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("setup.title")
                Text(management ? "切换模型不会改动已保存的待办。新模型校验并加载成功后才会生效。" :
                    "首次使用需要下载模型。之后可以离线识别聊天截图，图片和聊天内容始终留在这台设备上。")
                    .font(.subheadline).foregroundStyle(Color.bubbleMuted)
                    .lineSpacing(4)
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        Image(systemName: "cpu").foregroundStyle(Color.accentPurple)
                        Text(model.target.label).font(.subheadline.bold()).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 2)
                        Text(Q8Store.size(model.target.total)).font(.subheadline.bold()).monospacedDigit()
                    }
                    Label(model.sourceLabel, systemImage: model.plan?.onBackup == true
                          ? "arrow.triangle.2.circlepath" : "network")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(model.plan?.onBackup == true ? Color.brandAccent : Color.bubbleMuted)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("setup.provider")
                    Divider()
                    if model.busy || model.phase == .paused {
                        transfer
                    } else {
                        Toggle("仅在 Wi-Fi 下下载", isOn: $model.wifiOnly)
                            .font(.subheadline.weight(.medium)).tint(.successGreen)
                        if model.phase == .ready {
                            Label {
                                Text("已安装 · 可离线使用")
                            } icon: {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.successGreen)
                            }
                            .font(.footnote.bold())
                        }
                    }
                }
                .brandCard(padding: 18)
                if !model.message.isEmpty {
                    Text(model.message).font(.subheadline).foregroundStyle(model.phase == .failed ? Color.bubbleDanger : Color.bubbleMuted)
                        .accessibilityIdentifier("setup.message")
                }
                if !model.busy && model.phase != .boot {
                    if os_proc_available_memory() > 0 && os_proc_available_memory() < 1_800_000_000 {
                        Label("当前可用内存较少，加载模型时可能需要关闭其他应用。", systemImage: "memorychip")
                            .font(.footnote).foregroundStyle(Color.bubbleMuted)
                    }
                    if model.source.isEmpty || changeSource {
                        TextField("HTTPS 模型目录地址", text: $model.source)
                            .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                            .textFieldStyle(.roundedBorder).accessibilityIdentifier("setup.source")
                            .onAppear { changeSource = true }
                    }
                    Button {
                        if model.phase == .ready { confirmInstall = true } else { model.begin() }
                    } label: {
                        Label(buttonText, systemImage: "arrow.down.circle")
                    }
                    .buttonStyle(ScheduleWelcomeButtonStyle())
                    .disabled(model.checking || model.source.isEmpty)
                    .accessibilityIdentifier("setup.install")
                    if model.plan != nil {
                        Button("清除未完成的下载") { confirmDiscard = true }
                            .frame(maxWidth: .infinity).font(.footnote)
                    }
                    if management, model.plan == nil {
                        if !Q8Source.updateKey.isEmpty {
                            Button(model.checking ? "正在检查…" : "检查模型更新") { model.checkForUpdate() }
                                .disabled(model.checking).frame(maxWidth: .infinity)
                        }
                    }
                    if model.plan == nil {
                        if let previous = model.previous {
                            Button("恢复上一份模型 · r\(previous.package.revision)") { confirmRollback = true }
                                .accessibilityIdentifier("setup.rollback").frame(maxWidth: .infinity)
                            if management, model.current != nil {
                                Button("删除上一份模型", role: .destructive) { confirmClean = true }
                                    .frame(maxWidth: .infinity).font(.footnote)
                                    .accessibilityIdentifier("setup.clean")
                            }
                        }
                    }
                    if model.phase == .failed || management || changeSource {
                        if changeSource && model.source != Q8Source.modelScope.absoluteString {
                            Button("恢复魔搭优先和自动切换") {
                                model.source = Q8Source.modelScope.absoluteString
                                changeSource = false
                            }.frame(maxWidth: .infinity).font(.footnote)
                        }
                        Button(changeSource ? "收起下载地址" : "修改下载地址") { changeSource.toggle() }
                            .frame(maxWidth: .infinity).font(.footnote)
                    }
                } else if model.phase == .fetching {
                    Button("暂停下载") { model.pause() }
                        .buttonStyle(PrimaryActionButtonStyle())
                        .accessibilityIdentifier("setup.pause")
                }
                #if DEBUG && targetEnvironment(simulator)
                if model.source.hasPrefix("http://127.0.0.1:") {
                    Text("模拟器 · 下载来自这台 Mac 的本地服务").font(.caption).foregroundStyle(Color.bubbleMuted)
                        .frame(maxWidth: .infinity)
                }
                #endif
            }
            .foregroundStyle(Color.bubbleInk)
            .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 38)
            .frame(maxWidth: 480).frame(maxWidth: .infinity)
        }
        .background(Color.brandCream.ignoresSafeArea())
        .alert(buttonText + "？", isPresented: $confirmInstall) {
            Button("开始下载") { model.begin() }
            Button("取消", role: .cancel) {}
        } message: { Text("模型共 \(Q8Store.size(model.target.total))。将保留当前版本，便于回退。") }
        .alert("删除上一份模型？", isPresented: $confirmClean) {
            Button("删除备份", role: .destructive) { model.removePrevious() }
            Button("取消", role: .cancel) {}
        } message: { Text("删除后无法再回退。当前模型和待办会保留。") }
        .alert("清除未完成的下载？", isPresented: $confirmDiscard) {
            Button("清除下载", role: .destructive) { model.discardPending() }
            Button("取消", role: .cancel) {}
        } message: { Text("只清除本次未完成的文件，不影响已安装模型和本地待办。") }
        .alert("恢复上一份模型？", isPresented: $confirmRollback) {
            Button("恢复") { model.rollback() }
            Button("取消", role: .cancel) {}
        } message: { Text("校验成功后切换，现有待办保持不变。") }
    }

    @ViewBuilder private var transfer: some View {
        if [.fetching, .paused, .pausing].contains(model.phase) {
            let fraction = min(1, Double(model.progress) / Double(model.target.total))
            VStack(spacing: 10) {
                HStack {
                    Text(model.fileIndex == 0 ? "1 / 2   语言模型" : "2 / 2   视觉模型")
                    Spacer()
                    Text("\(Int(fraction * 100))%").bold().monospacedDigit().accessibilityIdentifier("setup.progress")
                }
                ProgressView(value: fraction).tint(.accentPurple)
                HStack {
                    Text("\(Q8Store.size(model.progress)) / \(Q8Store.size(model.target.total))")
                    Spacer()
                    Text(model.eta)
                }.font(.caption).foregroundStyle(Color.bubbleMuted)
            }.font(.subheadline)
        } else {
            HStack(spacing: 12) {
                ProgressView()
                Text(model.phase == .loading ? "正在测试本机能否运行模型…" :
                        model.phase == .verifying ? "正在核对 SHA-256…" : "检查存储空间和已下载文件…")
            }.font(.footnote)
        }
    }
}
#endif
