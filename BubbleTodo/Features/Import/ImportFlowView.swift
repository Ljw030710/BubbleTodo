import PhotosUI
import SwiftData
import SwiftUI

enum ImportEntryMode: Equatable {
    case manual
    case shortcutAutomatic
}

struct ImportFlowView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    private let initialImageData: Data?
    private let entryMode: ImportEntryMode
    private let queuedImportID: UUID?

    @StateObject private var viewModel = ImportFlowViewModel()
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var showingDateAnchor = false
    @State private var hasStartedInitialImport = false
    @State private var duplicateReceipt: ImportReceipt?
    @State private var savedImportID: UUID?
    @State private var userDiscarded = false
    @State private var operationError: String?
    @State private var isFinishing = false

    init(
        initialImageData: Data? = nil,
        entryMode: ImportEntryMode = .manual,
        queuedImportID: UUID? = nil
    ) {
        self.initialImageData = initialImageData
        self.entryMode = entryMode
        self.queuedImportID = queuedImportID
    }

    var body: some View {
        Group {
            if duplicateReceipt != nil {
                duplicateState
            } else {
                switch viewModel.stage {
                case .empty:
                    pickerState
                case .loadingImage:
                    processingState
                case .preview:
                    previewState
                case .readingText, .extracting:
                    processingState
                case .review:
                    ReviewView(
                        drafts: viewModel.drafts,
                        usedFallback: viewModel.usedFallback,
                        q8: viewModel.q8Result,
                        fingerprint: viewModel.imageFingerprint,
                        importID: entryMode == .shortcutAutomatic ? queuedImportID : nil,
                        onSaved: { id in
                            savedImportID = id
                            finishImport()
                        },
                        onDiscard: {
                            userDiscarded = true
                            finishImport()
                        }
                    )
                case .failed:
                    failedState
                }
            }
        }
        .bubblePage()
        .onChange(of: selectedPhoto) { _, item in
            viewModel.load(photo: item)
        }
        .task {
            startInitialImportIfNeeded()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background && (viewModel.stage == .readingText || viewModel.stage == .extracting) {
                viewModel.cancelProcessing()
            }
        }
        .onDisappear {
            if viewModel.stage != .review { viewModel.cancelProcessing() }
        }
        .interactiveDismissDisabled(preventsInteractiveDismiss)
        .alert("操作未完成", isPresented: Binding(
            get: { operationError != nil },
            set: { if !$0 { operationError = nil } }
        )) {
            Button("好", role: .cancel) { operationError = nil }
        } message: { Text(operationError ?? "请重试。") }
        .sheet(isPresented: $showingDateAnchor) {
            DateAnchorSheet(
                isConfirmed: $viewModel.isConversationDateConfirmed,
                date: $viewModel.conversationDate,
                captured: $viewModel.capturedAt
            )
        }
    }

    private var pickerState: some View {
        VStack(spacing: 0) {
            importHeader(title: "选择截图", trailingTitle: nil)

            Spacer(minLength: 16)

            VStack(spacing: 18) {
                BubbleMascotIllustration(compact: true)

                VStack(spacing: 8) {
                    Text("选择一张聊天截图")
                        .font(.title2.weight(.bold))
                    Text("截图在本机识别，确认后才会保存待办。")
                        .font(.body)
                        .foregroundStyle(Color.bubbleMuted)
                        .multilineTextAlignment(.center)
                        .lineSpacing(3)
                }

                PhotosPicker(selection: $selectedPhoto, matching: .images) {
                    Label("从照片中选择", systemImage: "photo.badge.plus")
                }
                .buttonStyle(PrimaryActionButtonStyle())

                Label("识别和整理均在这台 iPhone 上完成", systemImage: "lock.shield.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.bubbleMuted)
            }
            .padding(.horizontal, BubbleLayout.pagePadding)
            .frame(maxWidth: 520)

            Spacer(minLength: 24)
        }
    }

    private var previewState: some View {
        VStack(spacing: 0) {
            importHeader(title: "预览截图", trailingTitle: "时间") {
                showingDateAnchor = true
            }

            ScrollView {
                VStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Label("本机识别", systemImage: "cpu")
                                .font(.footnote.bold())
                                .foregroundStyle(Color.accentPurple)
                            Spacer()
                            Picker("聊天类型", selection: $viewModel.isGroup) {
                                Text("私聊").tag(false)
                                Text("群聊").tag(true)
                            }
                            .pickerStyle(.segmented)
                            .frame(maxWidth: 150)
                        }
                        Button { showingDateAnchor = true } label: {
                            HStack {
                                Image(systemName: "calendar.badge.clock")
                                Text(viewModel.isConversationDateConfirmed
                                    ? viewModel.conversationDate.formatted(date: .abbreviated, time: .shortened)
                                    : "确认对话和截图时间")
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption)
                            }
                            .font(.subheadline.weight(.semibold))
                        }
                        .accessibilityIdentifier("q8Clock")
                        Text(viewModel.isConversationDateConfirmed
                            ? "按对话时间换算日期，已过期的事项将逐条移除。"
                            : "时间未确认时只提取待办内容，不设置日期和提醒。")
                            .font(.footnote)
                            .foregroundStyle(Color.bubbleMuted)
                    }
                    .brandCard(padding: 14)

                    if let image = viewModel.previewImage {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity)
                            .frame(maxHeight: 470)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .padding(8)
                            .background(
                                Color.bubbleSurface,
                                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
                            )
                            .shadow(color: Color.bubbleInk.opacity(0.09), radius: 7, y: 4)
                            .accessibilityLabel("所选聊天截图预览")
                    }

                }
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, BubbleLayout.pagePadding)
                .padding(.vertical, 12)
            }
            .scrollIndicators(.hidden)

            HStack(spacing: 12) {
                PhotosPicker(selection: $selectedPhoto, matching: .images) {
                    Text("换一张")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryActionButtonStyle())

                Button("开始识别") {
                    beginRecognition()
                }
                .buttonStyle(PrimaryActionButtonStyle())
            }
            .padding(.horizontal, BubbleLayout.pagePadding)
            .padding(.top, 10)
            .padding(.bottom, 12)
            .background(Color.brandCream.opacity(0.97))
        }
    }

    private var processingState: some View {
        VStack(spacing: 0) {
            importHeader(title: "正在本机整理", trailingTitle: nil)

            ScrollView {
                VStack(spacing: 20) {
                    if let image = viewModel.previewImage {
                        ScanningScreenshot(image: image)
                    } else {
                        BubbleMascotIllustration(compact: true)
                            .brandCard(padding: 4)
                    }

                    HStack(spacing: 8) {
                        processingPill(index: 0, text: firstStatusText)
                        processingPill(index: 1, text: "理解约定")
                        processingPill(index: 2, text: "整理待办")
                    }
                    .frame(maxWidth: .infinity)

                    Text(processingDetail)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.bubbleMuted)
                        .multilineTextAlignment(.center)
                        .contentTransition(.opacity)

                    Button("取消") {
                        viewModel.cancelProcessing()
                    }
                    .font(.body.weight(.bold))
                    .foregroundStyle(Color.accentPurple)
                    .frame(minWidth: 80, minHeight: 44)
                }
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, BubbleLayout.pagePadding)
                .padding(.top, 16)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
        }
        .animation(.easeInOut(duration: 0.2), value: viewModel.stage)
    }

    private var firstStatusText: String {
        switch viewModel.stage {
        case .extracting: "已读取文字"
        case .loadingImage: "读取图片"
        default: "读取文字"
        }
    }

    private var processingDetail: String {
        switch viewModel.stage {
        case .loadingImage: "正在准备所选截图…"
        case .readingText: "正在读取聊天中的文字…"
        case .extracting: "正在从对话中提取待办…"
        default: "正在本机处理…"
        }
    }

    private func processingPill(index: Int, text: String) -> some View {
        let activeIndex: Int
        switch viewModel.stage {
        case .loadingImage, .readingText: activeIndex = 0
        case .extracting: activeIndex = 1
        default: activeIndex = 2
        }
        let isComplete = index < activeIndex
        let isActive = index == activeIndex

        return HStack(spacing: 4) {
            if isComplete {
                Image(systemName: "checkmark")
            }
            Text(text)
        }
        .font(.caption2.weight(.bold))
        .foregroundStyle(isActive || isComplete ? Color.bubbleInk : Color.bubbleMuted)
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .background(
            isComplete ? Color.accentCyan.opacity(0.72) :
                (isActive ? Color.brandYellow : Color.completedGray.opacity(0.18)),
            in: Capsule()
        )
        .fixedSize()
        .accessibilityLabel("\(text)，\(isComplete ? "已完成" : isActive ? "进行中" : "等待中")")
    }

    private var failedState: some View {
        VStack(spacing: 0) {
            importHeader(title: "识别未完成", trailingTitle: nil)

            Spacer()
            VStack(spacing: 18) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 46))
                    .foregroundStyle(Color.brandOrange)
                Text("本次识别未完成")
                    .font(.title2.weight(.bold))
                Text(viewModel.errorMessage)
                    .foregroundStyle(Color.bubbleMuted)
                    .multilineTextAlignment(.center)

                Button("返回预览") { viewModel.retry() }
                    .buttonStyle(PrimaryActionButtonStyle())

                PhotosPicker(selection: $selectedPhoto, matching: .images) {
                    Text("换一张")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryActionButtonStyle())
            }
            .frame(maxWidth: 480)
            .padding(BubbleLayout.pagePadding)
            Spacer()
        }
    }

    private func importHeader(
        title: String,
        trailingTitle: String?,
        trailingAction: @escaping () -> Void = {}
    ) -> some View {
        ZStack {
            Text(title)
                .font(.headline.weight(.bold))

            HStack {
                BubbleTopButton(title: "返回", icon: "chevron.left") {
                    finishImport()
                }
                Spacer()
                if let trailingTitle {
                    BubbleTopButton(title: trailingTitle, action: trailingAction)
                }
            }
        }
        .padding(.horizontal, BubbleLayout.pagePadding)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private var preventsInteractiveDismiss: Bool {
        if entryMode == .manual {
            return viewModel.stage == .review
        }

        return true
    }

    private func startInitialImportIfNeeded() {
        guard !hasStartedInitialImport, let initialImageData else { return }
        hasStartedInitialImport = true
        viewModel.load(imageData: initialImageData)

#if DEBUG
        if ShortcutAutoSaveDemo.isEnabled && viewModel.stage == .preview { beginRecognition() }
#endif
    }

    private var duplicateState: some View {
        VStack(spacing: 22) {
            Image(systemName: "doc.on.doc")
                .font(.system(size: 48))
                .foregroundStyle(Color.brandOrange)
            Text("这张截图已整理过")
                .font(.title2.bold())
            Text("已有导入记录，本次没有重复创建待办。")
                .foregroundStyle(Color.bubbleMuted)
            Button("查看单时间轴", action: finishImport)
                .buttonStyle(PrimaryActionButtonStyle())
            if duplicateReceipt?.id != queuedImportID {
                Button("仍然重新识别（会新增待办）") {
                    duplicateReceipt = nil
                    beginRecognition(allowDuplicate: true)
                }
                .frame(minHeight: 44)
            }
        }
        .padding(BubbleLayout.pagePadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func beginRecognition(allowDuplicate: Bool = false) {
        guard let hash = viewModel.imageFingerprint else { return }
        userDiscarded = false
        do {
            // A committed batch wins even if the process died before queue acknowledgement.
            if let id = queuedImportID,
               let receipt = try ImportPersistence.receipt(id: id, in: modelContext) {
                duplicateReceipt = receipt
                return
            }
            if !allowDuplicate,
               let receipt = try ImportPersistence.duplicate(fingerprint: hash, in: modelContext) {
                duplicateReceipt = receipt
                return
            }
            viewModel.startRecognition()
        } catch {
            operationError = "暂时无法核对导入记录，请重试。\n\(error.localizedDescription)"
        }
    }

    private func finishImport() {
        guard !isFinishing else { return }
        isFinishing = true
        viewModel.cancelProcessing()
        Task { @MainActor in
            do {
                if let id = queuedImportID {
                    if savedImportID != nil || duplicateReceipt != nil || userDiscarded {
                        try await ShortcutImportStore.shared.complete(id)
                    } else {
                        // Leaving an unfinished flow pauses it instead of discarding its image.
                        try await ShortcutImportStore.shared.pause(id)
                    }
                }
                viewModel.clearSession()
                selectedPhoto = nil
                dismiss()
            } catch {
                operationError = "进度暂时无法更新，截图仍保留，请重试。\n\(error.localizedDescription)"
            }
            isFinishing = false
        }
    }
}

private struct ScanningScreenshot: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let image: UIImage
    @State private var progress: CGFloat = -0.15

    var body: some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFit()
            .frame(maxWidth: .infinity)
            .frame(maxHeight: 470)
            .opacity(0.58)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                GeometryReader { proxy in
                    LinearGradient(
                        colors: [.clear, Color.brandYellow.opacity(0.78), .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 48)
                    .offset(y: reduceMotion ? proxy.size.height * 0.45 : proxy.size.height * progress)
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .padding(8)
            .background(Color.bubbleSurface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: Color.bubbleInk.opacity(0.09), radius: 7, y: 4)
            .task {
                guard !reduceMotion else { return }
                progress = -0.15
                withAnimation(.linear(duration: 1.4).repeatForever(autoreverses: false)) {
                    progress = 1.1
                }
            }
            .accessibilityLabel("正在扫描所选聊天截图")
    }
}

private struct DateAnchorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var isConfirmed: Bool
    @Binding var date: Date

    @Binding var captured: Date

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("用最后一条消息的时间理解“明天”。请检查截图时间，特别是从相册导入的旧图。无法确定时请关闭时间确认。")
                        .font(.subheadline)
                        .foregroundStyle(Color.bubbleMuted)
                        .lineSpacing(3)
                    Toggle("我能确认对话时间", isOn: $isConfirmed)
                        .tint(.successGreen)
                    if isConfirmed {
                        DatePicker("截图时间", selection: $captured, in: ...Date.now,
                                   displayedComponents: [.date, .hourAndMinute])
                            .onChange(of: captured) { _, value in
                                if date > value { date = value }
                            }
                        DatePicker("最后一条消息", selection: $date, in: ...captured,
                                   displayedComponents: [.date, .hourAndMinute])
                        Text("时区 · " + TimeZone.current.identifier)
                            .font(.caption).foregroundStyle(Color.bubbleMuted)
                    }
                }
                .brandCard()
                .padding(BubbleLayout.pagePadding)
            }
            .bubblePage()
            .navigationTitle("对话和截图时间")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .fontWeight(.bold)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
