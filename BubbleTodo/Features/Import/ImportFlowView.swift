import PhotosUI
import SwiftData
import SwiftUI

enum ImportEntryMode: Equatable {
    case manual
    case shortcutAutomatic
}

private enum ShortcutSaveState: Equatable {
    case waiting
    case saving
    case saved(Int)
    case empty
    case undone
    case failed(String)
}

struct ImportFlowView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    private let initialImageData: Data?
    private let entryMode: ImportEntryMode
    private let queuedImportID: UUID?

    @StateObject private var viewModel = ImportFlowViewModel()
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var showingDateAnchor = false
    @State private var hasStartedInitialImport = false
    @State private var shortcutSaveState: ShortcutSaveState = .waiting
    @State private var duplicateReceipt: ImportReceipt?
    @State private var savedImportID: UUID?
    @State private var userDiscarded = false
    @State private var operationError: String?
    @State private var isFinishing = false
    @State private var showingUndo = false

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
                if entryMode == .shortcutAutomatic && !viewModel.usedFallback {
                    shortcutResultState
                } else {
                    ReviewView(
                        drafts: viewModel.drafts,
                        usedFallback: viewModel.usedFallback,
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
                }
            case .failed:
                failedState
            }
            }
        }
        .bubblePage()
        .preferredColorScheme(.light)
        .onChange(of: selectedPhoto) { _, item in
            viewModel.load(photo: item)
        }
        .onChange(of: viewModel.stage) { _, stage in
            guard entryMode == .shortcutAutomatic, stage == .review,
                  !viewModel.usedFallback else { return }
            saveShortcutDraftsAutomatically()
        }
        .task {
            startInitialImportIfNeeded()
        }
        .onDisappear {
            viewModel.cancelProcessing()
        }
        .interactiveDismissDisabled(preventsInteractiveDismiss)
        .alert("操作未完成", isPresented: Binding(
            get: { operationError != nil },
            set: { if !$0 { operationError = nil } }
        )) {
            Button("好", role: .cancel) { operationError = nil }
        } message: { Text(operationError ?? "请重试。") }
        .confirmationDialog("撤销本次导入？", isPresented: $showingUndo) {
            Button("撤销本次导入", role: .destructive) { undoImport() }
                .accessibilityIdentifier("confirmUndoImport")
            Button("取消", role: .cancel) {}
        } message: {
            Text("只删除本次导入的待办，包括你对它们所做的编辑；其他待办不受影响。")
        }
        .sheet(isPresented: $showingDateAnchor) {
            DateAnchorSheet(
                isConfirmed: $viewModel.isConversationDateConfirmed,
                date: $viewModel.conversationDate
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
                    Text("一次处理一张图片。截图、OCR 和模型结果都不会上传。")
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
            importHeader(title: "预览截图", trailingTitle: "更多") {
                showingDateAnchor = true
            }

            ScrollView {
                VStack(spacing: 16) {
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

                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "info.circle.fill")
                            .font(.title3)
                            .foregroundStyle(Color.accentCyan)
                        Text("识别在本机完成；成功或取消后可立即删除临时图片。")
                            .font(.subheadline)
                            .foregroundStyle(Color.bubbleMuted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .brandCard(padding: 14)

                    if viewModel.isConversationDateConfirmed {
                        HStack(spacing: 10) {
                            Image(systemName: "calendar.badge.checkmark")
                                .foregroundStyle(Color.accentPurple)
                            Text("对话日期：\(viewModel.conversationDate.formatted(date: .abbreviated, time: .omitted))")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Button("修改") { showingDateAnchor = true }
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Color.accentPurple)
                        }
                        .brandCard(padding: 13)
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

    private var shortcutResultState: some View {
        VStack(spacing: 0) {
            importHeader(title: "快捷指令自动整理", trailingTitle: nil)

            ScrollView {
                Group {
                    switch shortcutSaveState {
                    case .waiting, .saving:
                        shortcutSavingContent
                    case .saved(let count):
                        shortcutSavedContent(count: count)
                    case .empty:
                        shortcutEmptyContent
                    case .undone:
                        Text("已撤销本次导入")
                            .font(.title2.bold())
                            .frame(maxWidth: .infinity, minHeight: 240)
                    case .failed(let message):
                        shortcutSaveFailedContent(message: message)
                    }
                }
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, BubbleLayout.pagePadding)
                .padding(.top, 28)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)

            shortcutResultButton
                .padding(.horizontal, BubbleLayout.pagePadding)
                .padding(.top, 10)
                .padding(.bottom, 12)
                .background(Color.brandCream.opacity(0.97))
        }
    }

    private var shortcutSavingContent: some View {
        VStack(spacing: 18) {
            ProgressView()
                .controlSize(.large)
                .tint(Color.brandOrange)
            Text("正在自动保存…")
                .font(.title2.weight(.bold))
            Text("识别已经完成，正在把结果写入这台 iPhone 的单时间轴。")
                .font(.body)
                .foregroundStyle(Color.bubbleMuted)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
        }
        .frame(maxWidth: .infinity, minHeight: 330)
    }

    private func shortcutSavedContent(count: Int) -> some View {
        VStack(spacing: 18) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 58, weight: .semibold))
                .foregroundStyle(Color.successGreen)
                .symbolEffect(.bounce, value: count)
                .accessibilityHidden(true)

            VStack(spacing: 7) {
                Text("已自动保存 \(count) 条待办")
                    .font(.system(.title, design: .rounded, weight: .bold))
                Text("最新聊天截图已在本机完成整理，结果已经进入单时间轴。")
                    .font(.body)
                    .foregroundStyle(Color.bubbleMuted)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
            }

            VStack(spacing: 10) {
                ForEach(Array(viewModel.drafts.prefix(4))) { draft in
                    shortcutDraftCard(draft)
                }

                if viewModel.drafts.count > 4 {
                    Text("另有 \(viewModel.drafts.count - 4) 条已保存")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.bubbleMuted)
                }
            }

            Button("撤销本次导入", role: .destructive) { showingUndo = true }
                .frame(minHeight: 44)
        }
    }

    private var shortcutEmptyContent: some View {
        VStack(spacing: 17) {
            Image(systemName: "text.magnifyingglass")
                .font(.system(size: 52, weight: .semibold))
                .foregroundStyle(Color.accentCyan)
                .accessibilityHidden(true)
            Text("没有找到明确待办")
                .font(.title2.weight(.bold))
            Text("本次没有写入空内容。你可以换一张更清晰、包含完整上下文的聊天截图。")
                .font(.body)
                .foregroundStyle(Color.bubbleMuted)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
        }
        .frame(maxWidth: .infinity, minHeight: 330)
    }

    private func shortcutSaveFailedContent(message: String) -> some View {
        VStack(spacing: 17) {
            Image(systemName: "externaldrive.badge.exclamationmark")
                .font(.system(size: 52, weight: .semibold))
                .foregroundStyle(Color.brandOrange)
                .accessibilityHidden(true)
            Text("自动保存未完成")
                .font(.title2.weight(.bold))
            Text(message)
                .font(.body)
                .foregroundStyle(Color.bubbleMuted)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
            Text("识别结果仍保留在当前页面，点击下方按钮即可重新保存。")
                .font(.footnote)
                .foregroundStyle(Color.bubbleMuted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 330)
    }

    @ViewBuilder
    private var shortcutResultButton: some View {
        switch shortcutSaveState {
        case .waiting, .saving:
            Button("正在自动保存") {}
                .buttonStyle(PrimaryActionButtonStyle())
                .disabled(true)
        case .saved:
            Button("查看单时间轴", action: finishImport)
                .buttonStyle(PrimaryActionButtonStyle())
        case .empty, .undone:
            Button("返回单时间轴", action: finishImport)
                .buttonStyle(PrimaryActionButtonStyle())
        case .failed:
            Button("重新保存") {
                shortcutSaveState = .waiting
                saveShortcutDraftsAutomatically()
            }
            .buttonStyle(PrimaryActionButtonStyle())
        }
    }

    private func shortcutDraftCard(_ draft: TodoDraft) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "checkmark")
                .font(.caption.weight(.black))
                .foregroundStyle(Color.bubbleInk)
                .frame(width: 28, height: 28)
                .background(Color.brandYellow, in: Circle())

            VStack(alignment: .leading, spacing: 5) {
                Text(draft.title)
                    .font(.body.weight(.bold))
                    .foregroundStyle(Color.bubbleInk)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if let day = draft.dueDay {
                    HStack(spacing: 5) {
                        Text(TodoDate.displayDay(day))
                        if let minutes = draft.dueTimeMinutes {
                            Text("·")
                            Text(TodoDate.displayTime(minutes))
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(Color.bubbleMuted)
                } else {
                    Text("待安排时间")
                        .font(.caption)
                        .foregroundStyle(Color.bubbleMuted)
                }
            }
        }
        .brandCard(padding: 13)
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
        case .extracting: "正在识别仍然有效的事项…"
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

        if entryMode == .shortcutAutomatic, viewModel.stage == .preview {
            beginRecognition()
        }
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

    private func saveShortcutDraftsAutomatically() {
        guard entryMode == .shortcutAutomatic, !viewModel.usedFallback,
              shortcutSaveState == .waiting,
              let hash = viewModel.imageFingerprint else { return }
        let drafts = viewModel.drafts.filter {
            !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        shortcutSaveState = .saving
        let importID = queuedImportID ?? UUID()
        do {
            let receipt = try ImportPersistence.save(
                drafts: drafts, id: importID, fingerprint: hash,
                needsReview: true, in: modelContext
            )
            savedImportID = importID
            shortcutSaveState = receipt.wasUndone ? .undone :
                (receipt.itemCount == 0 ? .empty : .saved(receipt.itemCount))
        } catch {
            shortcutSaveState = .failed("本次识别结果没有写入时间轴。\n\(error.localizedDescription)")
        }
    }

    private func undoImport() {
        guard let id = savedImportID else { return }
        do {
            try ImportPersistence.undo(id: id, in: modelContext)
            shortcutSaveState = .undone
        } catch {
            operationError = "撤销未保存，请重试。\n\(error.localizedDescription)"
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

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("如果聊天里出现“明天”或“下周六”，确认对话发生日期能帮助本地模型换算。不能确定时请保持关闭。")
                        .font(.subheadline)
                        .foregroundStyle(Color.bubbleMuted)
                        .lineSpacing(3)
                        .brandCard()

                    VStack(spacing: 16) {
                        Toggle("我能确认对话日期", isOn: $isConfirmed)
                            .tint(.successGreen)
                        if isConfirmed {
                            DatePicker("对话日期", selection: $date, displayedComponents: .date)
                        }
                    }
                    .brandCard()
                }
                .padding(BubbleLayout.pagePadding)
            }
            .bubblePage()
            .navigationTitle("对话日期")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .fontWeight(.bold)
                }
            }
        }
        .presentationDetents([.medium])
        .preferredColorScheme(.light)
    }
}
