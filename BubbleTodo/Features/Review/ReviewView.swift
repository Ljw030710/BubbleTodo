import SwiftData
import SwiftUI

private struct ReviewRow: Identifiable {
    let id: UUID
    var draft: TodoDraft
    var isSelected: Bool

    init(draft: TodoDraft) {
        id = draft.id
        self.draft = draft
        isSelected = draft.isPreselected
    }
}

struct ReviewView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.modelContext) private var modelContext

    let usedFallback: Bool
    let q8: Q8Result?
    let fingerprint: String?
    let importID: UUID?
    let onSaved: (UUID) -> Void
    let onDiscard: () -> Void

    @State private var rows: [ReviewRow]
    @State private var editingDraft: TodoDraft?
    @State private var saveError: String?
    @State private var showingDiscardConfirmation = false
    @State private var isSaving = false

    init(
        drafts: [TodoDraft],
        usedFallback: Bool,
        q8: Q8Result? = nil,
        fingerprint: String? = nil,
        importID: UUID? = nil,
        onSaved: @escaping (UUID) -> Void,
        onDiscard: @escaping () -> Void
    ) {
        self.usedFallback = usedFallback
        self.q8 = q8
        self.fingerprint = fingerprint
        self.importID = importID
        self.onSaved = onSaved
        self.onDiscard = onDiscard
        _rows = State(initialValue: drafts.map(ReviewRow.init(draft:)))
    }

    private var selectedCount: Int {
        rows.filter(\.isSelected).count
    }

    var body: some View {
        VStack(spacing: 0) {
            reviewHeader

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .center) {
                        Text("识别到 \(rows.count) 条")
                            .font(.system(.title, design: .rounded, weight: .bold))
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        if !rows.isEmpty {
                            Button(selectedCount == rows.count ? "取消全选" : "全选") {
                                let shouldSelect = selectedCount != rows.count
                                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                                    for index in rows.indices {
                                        rows[index].isSelected = shouldSelect
                                    }
                                }
                            }
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color.bubbleInk)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 8)
                            .background(Color.accentCyan.opacity(0.7), in: Capsule())
                            .disabled(isSaving)
                        }
                    }

                    if let q8 {
                        Label(q8.summary, systemImage: q8.cancellationMentioned ? "exclamationmark.triangle.fill" : "cpu")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(q8.cancellationMentioned ? Color.bubbleWarning : Color.brandAccent)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .brandCard(padding: 14)
                            .accessibilityIdentifier("q8Result")
                    }
                    if rows.isEmpty {
                        emptyState
                    } else {
                        ForEach($rows) { $row in
                            ReviewCandidateCard(row: $row) {
                                editingDraft = row.draft
                            } delete: {
                                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) {
                                    rows.removeAll { $0.id == row.id }
                                }
                            }
                            .disabled(isSaving)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                        }
                    }

                    Button {
                        rows.append(ReviewRow(draft: TodoDraft(title: "新待办")))
                    } label: {
                        Label("添加一条", systemImage: "plus")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Color.brandAccent)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .disabled(isSaving)

                    warningCard
                }
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, BubbleLayout.pagePadding)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
        }
        .bubblePage()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bottomButton
        }
        .sheet(item: $editingDraft) { draft in
            DraftEditorView(draft: draft) { updated in
                guard let index = rows.firstIndex(where: { $0.id == updated.id }) else { return }
                rows[index].draft = updated
            }
        }
        .alert("无法保存", isPresented: Binding(
            get: { saveError != nil },
            set: { if !$0 { saveError = nil } }
        )) {
            Button("好", role: .cancel) { saveError = nil }
        } message: {
            Text(saveError ?? "未知错误")
        }
        .confirmationDialog("放弃本次导入？", isPresented: $showingDiscardConfirmation) {
            Button("放弃且不保存", role: .destructive) { onDiscard() }
            Button("继续确认", role: .cancel) {}
        } message: {
            Text(rows.isEmpty ? "本次不会创建待办。" : "识别结果和你做的修改都不会保存。")
        }
    }

    private var reviewHeader: some View {
        ZStack {
            Text("确认待办")
                .font(.headline.weight(.bold))
            HStack {
                BubbleTopButton(title: "返回", icon: "chevron.left") {
                    showingDiscardConfirmation = true
                }
                Spacer()
            }
        }
        .bubbleTopBar()
        .padding(.horizontal, BubbleLayout.pagePadding)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private var emptyState: some View {
        VStack(spacing: 13) {
            Image(systemName: "checkmark.bubble.fill")
                .font(.system(size: 44))
                .foregroundStyle(Color.accentCyan)
            Text("没有待办需要确认")
                .font(.headline)
            Text("这张截图里没有识别到明确安排。你可以手动添加一条，或结束本次导入。")
                .font(.subheadline)
                .foregroundStyle(Color.bubbleMuted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 200)
        .brandCard()
    }

    private var warningCard: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: usedFallback ? "exclamationmark.triangle.fill" : "checkmark.shield.fill")
                .foregroundStyle(usedFallback ? Color.brandOrange : Color.successGreen)
            Text(usedFallback
                 ? "这张截图只做了文字识别，日期和时间可能没有找全，请逐条确认后再保存。"
                 : "本地模型可能误解人名、相对日期或已取消的安排。保存前请确认标题、日期和时间。")
                .font(.footnote)
                .foregroundStyle(Color.bubbleMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .background(Color.brandYellow.opacity(0.2), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .stroke(Color.brandYellow.opacity(0.55), lineWidth: 1)
        }
    }

    private var bottomButton: some View {
        Group {
            if selectedCount == 0 {
                Button(rows.isEmpty ? "完成，不保存" : "不保存并结束") {
                    showingDiscardConfirmation = true
                }
            } else {
                Button {
                    saveSelected()
                } label: {
                    HStack(spacing: 8) {
                        if isSaving { ProgressView() }
                        Text(isSaving ? "正在保存" : "保存 \(selectedCount) 条到时间轴")
                    }
                }
            }
        }
        .buttonStyle(PrimaryActionButtonStyle())
        .disabled(isSaving)
        .padding(.horizontal, BubbleLayout.pagePadding)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .background(Color.brandCream)
    }

    private func saveSelected() {
        guard !isSaving else { return }
        let selectedDrafts = rows.filter(\.isSelected).map(\.draft)
        guard !selectedDrafts.isEmpty else {
            showingDiscardConfirmation = true
            return
        }

        isSaving = true
        saveError = nil
        let id = importID ?? UUID()
        do {
            try ImportPersistence.save(
                drafts: selectedDrafts,
                id: id,
                fingerprint: fingerprint ?? id.uuidString,
                needsReview: false,
                in: modelContext
            )
            isSaving = false
            onSaved(id)
        } catch {
            modelContext.rollback()
            isSaving = false
            saveError = error.localizedDescription
        }
    }
}

private struct ReviewCandidateCard: View {
    @Binding var row: ReviewRow
    let edit: () -> Void
    let delete: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button {
                row.isSelected.toggle()
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(row.isSelected ? Color.brandYellow : Color.bubbleSurface)
                        .overlay {
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .stroke(row.isSelected ? Color.brandYellow : Color.bubbleLine, lineWidth: 2)
                        }
                    if row.isSelected {
                        Image(systemName: "checkmark")
                            .font(.caption.weight(.black))
                            .foregroundStyle(Color.bubbleOnYellow)
                    }
                }
                .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .frame(minWidth: 38, minHeight: 44, alignment: .top)
            .accessibilityLabel(row.isSelected ? "不保存这条" : "保存这条")

            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 10) {
                    Text(row.draft.title)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(Color.bubbleInk)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .lineLimit(3)
                        .opacity(contentOpacity)

                    Button("编辑", action: edit)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.brandAccent)
                        .frame(minWidth: 44, minHeight: 32)
                }

                AdaptiveRow(spacing: 9) {
                    draftValue(icon: "calendar", text: row.draft.dueDay.map { TodoDate.compactDay($0) } ?? "待安排")
                    draftValue(icon: "clock", text: row.draft.dueTimeMinutes.map(TodoDate.displayTime) ?? "未设置")
                }
                .opacity(contentOpacity)

                if let concern = row.draft.concern {
                    Label(concern.label, systemImage: "exclamationmark.circle")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.bubbleWarning)
                }

                if !row.draft.note.isEmpty {
                    Text(row.draft.note)
                        .font(.subheadline)
                        .foregroundStyle(Color.bubbleMuted)
                        .lineLimit(3)
                        .opacity(contentOpacity)
                }
            }
        }
        .brandCard(padding: 15)
        .contextMenu {
            Button(action: edit) {
                Label("编辑", systemImage: "pencil")
            }
            Button(role: .destructive, action: delete) {
                Label("删除候选", systemImage: "trash")
            }
        }
    }

    // Dims what will not be saved. The concern label stays readable: it explains why.
    private var contentOpacity: Double { row.isSelected ? 1 : 0.58 }

    private func draftValue(icon: String, text: String) -> some View {
        Label(text, systemImage: icon)
            .font(.caption.weight(.semibold))
            .foregroundStyle(Color.bubbleMuted)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .frame(maxWidth: .infinity, minHeight: 38, alignment: .leading)
            .padding(.horizontal, 10)
            .background(Color.bubbleField, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
}

private struct DraftEditorView: View {
    @Environment(\.dismiss) private var dismiss
    let original: TodoDraft
    let onSave: (TodoDraft) -> Void

    @State private var title: String
    @State private var hasDate: Bool
    @State private var dueDate: Date
    @State private var hasTime: Bool
    @State private var dueTime: Date
    @State private var note: String

    init(draft: TodoDraft, onSave: @escaping (TodoDraft) -> Void) {
        original = draft
        self.onSave = onSave
        _title = State(initialValue: draft.title)
        _hasDate = State(initialValue: draft.dueDay != nil)
        _dueDate = State(initialValue: draft.dueDay.flatMap { TodoDate.date(from: $0) } ?? .now)
        _hasTime = State(initialValue: draft.dueTimeMinutes != nil)
        _dueTime = State(initialValue: draft.dueTimeMinutes.map { TodoDate.timeDate(minutes: $0) } ?? .now)
        _note = State(initialValue: draft.note)
    }

    var body: some View {
        VStack(spacing: 0) {
            editorHeader

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 16) {
                        fieldLabel("标题")
                        TextField("要做什么？", text: $title, axis: .vertical)
                            .lineLimit(1...3)
                            .padding(13)
                            .background(Color.bubbleField, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                        Toggle("设置日期", isOn: $hasDate)
                            .font(.body.weight(.semibold))
                            .tint(.successGreen)

                        if hasDate {
                            AdaptiveRow {
                                compactDateField(title: "日期", picker: AnyView(
                                    DatePicker("日期", selection: $dueDate, displayedComponents: .date)
                                        .labelsHidden()
                                        .bubbleDatePicker()
                                ))

                                compactDateField(title: "时间", picker: AnyView(
                                    Group {
                                        if hasTime {
                                            DatePicker("时间", selection: $dueTime, displayedComponents: .hourAndMinute)
                                                .labelsHidden()
                                                .bubbleDatePicker()
                                        } else {
                                            Button("未设置") { hasTime = true }
                                                .foregroundStyle(Color.bubbleMuted)
                                        }
                                    }
                                ))
                            }

                            Toggle("具体时间", isOn: $hasTime)
                                .font(.body.weight(.semibold))
                                .tint(.successGreen)
                        }

                        fieldLabel("备注")
                        TextEditor(text: $note)
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 100)
                            .padding(8)
                            .background(Color.bubbleField, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .brandCard()

                    Button("保存修改", action: save)
                        .buttonStyle(PrimaryActionButtonStyle())
                        .disabled(cleanTitle.isEmpty)
                }
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .padding(BubbleLayout.pagePadding)
            }
            .scrollIndicators(.hidden)
        }
        .bubblePage()
        .onChange(of: hasDate) { _, enabled in
            if !enabled { hasTime = false }
        }
    }

    private var editorHeader: some View {
        ZStack {
            Text("编辑待办")
                .font(.headline.weight(.bold))
            HStack {
                Button("取消") { dismiss() }
                Spacer()
                Button("完成", action: save)
                    .fontWeight(.bold)
                    .disabled(cleanTitle.isEmpty)
            }
            .foregroundStyle(Color.brandAccent)
        }
        .bubbleTopBar()
        .frame(minHeight: 44)
        .padding(.horizontal, BubbleLayout.pagePadding)
        .padding(.top, 8)
    }

    private var cleanTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.bold))
            .foregroundStyle(Color.bubbleMuted)
    }

    private func compactDateField(title: String, picker: AnyView) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            fieldLabel(title)
            picker
                .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.bubbleField, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func save() {
        guard !cleanTitle.isEmpty else { return }
        var updated = original
        updated.title = cleanTitle
        updated.dueDay = hasDate ? TodoDate.dayString(from: dueDate) : nil
        updated.dueTimeMinutes = hasDate && hasTime ? TodoDate.minutes(from: dueTime) : nil
        updated.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.concern = nil // The user has just checked it.
        onSave(updated)
        dismiss()
    }
}
