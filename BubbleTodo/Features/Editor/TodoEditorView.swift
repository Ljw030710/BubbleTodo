import SwiftData
import SwiftUI

struct TodoEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let item: TodoItem?

    @State private var title: String
    @State private var hasDate: Bool
    @State private var dueDate: Date
    @State private var hasTime: Bool
    @State private var dueTime: Date
    @State private var note: String
    @State private var isCompleted: Bool
    @State private var needsReview: Bool
    @State private var showingDeleteConfirmation = false
    @State private var isSaving = false
    @State private var isDeleting = false
    @State private var persistenceErrorTitle = ""
    @State private var persistenceErrorMessage: String?

    init(item: TodoItem?) {
        self.item = item
        let parsedDate = item?.dueDay.flatMap { TodoDate.date(from: $0) } ?? .now
        _title = State(initialValue: item?.title ?? "")
        _hasDate = State(initialValue: item?.dueDay != nil)
        _dueDate = State(initialValue: parsedDate)
        _hasTime = State(initialValue: item?.dueTimeMinutes != nil)
        _dueTime = State(initialValue: item?.dueTimeMinutes.map { TodoDate.timeDate(minutes: $0) } ?? .now)
        _note = State(initialValue: item?.note ?? "")
        _isCompleted = State(initialValue: item?.isCompleted ?? false)
        _needsReview = State(initialValue: item?.needsReview ?? false)
    }

    var body: some View {
        VStack(spacing: 0) {
            editorHeader

            ScrollView {
                VStack(spacing: 20) {
                    editorCard

                    Button(item == nil ? "保存待办" : "保存修改") {
                        save()
                    }
                    .buttonStyle(PrimaryActionButtonStyle())
                    .disabled(cleanTitle.isEmpty || isBusy)

                    if item != nil {
                        Button("删除待办", role: .destructive) {
                            showingDeleteConfirmation = true
                        }
                        .font(.body.weight(.bold))
                        .foregroundStyle(Color.bubbleDanger)
                        .frame(minHeight: 44)
                        .disabled(isBusy)
                    }
                }
                .frame(maxWidth: 580)
                .frame(maxWidth: .infinity)
                .padding(BubbleLayout.pagePadding)
            }
            .scrollIndicators(.hidden)
        }
        .disabled(isBusy)
        .bubblePage()
        .onChange(of: hasDate) { _, enabled in
            if !enabled { hasTime = false }
        }
        .confirmationDialog("确定删除这条待办？", isPresented: $showingDeleteConfirmation) {
            Button("删除", role: .destructive) { delete() }
                .disabled(isBusy)
            Button("取消", role: .cancel) {}
        }
        .alert(persistenceErrorTitle, isPresented: Binding(
            get: { persistenceErrorMessage != nil },
            set: { if !$0 { persistenceErrorMessage = nil } }
        )) {
            Button("好", role: .cancel) { persistenceErrorMessage = nil }
        } message: {
            Text(persistenceErrorMessage ?? "未知错误")
        }
    }

    private var editorHeader: some View {
        ZStack {
            Text(item == nil ? "新建待办" : "编辑待办")
                .font(.headline.weight(.bold))

            HStack {
                Button("取消") { dismiss() }
                    .disabled(isBusy)
                Spacer()
                Button {
                    save()
                } label: {
                    if isSaving {
                        ProgressView()
                    } else {
                        Text("完成")
                    }
                }
                .fontWeight(.bold)
                .disabled(cleanTitle.isEmpty || isBusy)
            }
            .foregroundStyle(Color.brandAccent)
        }
        .bubbleTopBar()
        .frame(minHeight: 44)
        .padding(.horizontal, BubbleLayout.pagePadding)
        .padding(.top, 8)
    }

    private var editorCard: some View {
        VStack(alignment: .leading, spacing: 17) {
            fieldLabel("标题")
            TextField("要做什么？", text: $title, axis: .vertical)
                .lineLimit(1...3)
                .font(.body.weight(.semibold))
                .padding(13)
                .background(Color.bubbleField, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            Toggle("设置日期", isOn: $hasDate)
                .font(.body.weight(.semibold))
                .tint(.successGreen)

            if hasDate {
                AdaptiveRow {
                    VStack(alignment: .leading, spacing: 7) {
                        fieldLabel("日期")
                        DatePicker("日期", selection: $dueDate, displayedComponents: .date)
                            .labelsHidden()
                            .bubbleDatePicker()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(11)
                    .background(Color.bubbleField, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                    VStack(alignment: .leading, spacing: 7) {
                        fieldLabel("时间")
                        if hasTime {
                            DatePicker("时间", selection: $dueTime, displayedComponents: .hourAndMinute)
                                .labelsHidden()
                                .bubbleDatePicker()
                        } else {
                            Button("未设置") { hasTime = true }
                                .foregroundStyle(Color.bubbleMuted)
                                .frame(minHeight: 34)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(11)
                    .background(Color.bubbleField, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                }

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("具体时间")
                            .font(.body.weight(.semibold))
                        Text(hasTime ? "已设置" : "仅按日期安排")
                            .font(.caption)
                            .foregroundStyle(Color.bubbleMuted)
                    }
                    Spacer()
                    Toggle("具体时间", isOn: $hasTime)
                        .labelsHidden()
                        .tint(.successGreen)
                }
            }

            fieldLabel("备注")
            TextEditor(text: $note)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 110)
                .padding(8)
                .background(Color.bubbleField, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            if let item {
                if item.needsReview {
                    Toggle("仍需核对", isOn: $needsReview)
                        .tint(.brandOrange)
                        .accessibilityIdentifier("needsReviewToggle")
                    Text("核对标题、日期及是否已取消后，关闭此开关并保存。")
                        .font(.footnote)
                        .foregroundStyle(Color.bubbleMuted)
                }
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("状态")
                            .font(.body.weight(.semibold))
                        Text(item.source.displayName)
                            .font(.caption)
                            .foregroundStyle(Color.bubbleMuted)
                    }
                    Spacer()
                    Button {
                        isCompleted.toggle()
                    } label: {
                        Text(isCompleted ? "已完成" : "标记完成")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(isCompleted ? Color.bubbleInk : Color.brandAccent)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 8)
                            .background(
                                isCompleted ? Color.accentCyan.opacity(0.7) : Color.accentPurple.opacity(0.14),
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .brandCard()
    }

    private var cleanTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isBusy: Bool {
        isSaving || isDeleting
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.bold))
            .foregroundStyle(Color.bubbleMuted)
    }

    private func save() {
        guard !isBusy, !cleanTitle.isEmpty else { return }
        isSaving = true
        persistenceErrorMessage = nil

        let dueDay = hasDate ? TodoDate.dayString(from: dueDate) : nil
        let dueMinutes = hasDate && hasTime ? TodoDate.minutes(from: dueTime) : nil
        let now = Date.now

        let savedItem: TodoItem
        if let item {
            item.title = cleanTitle
            item.dueDay = dueDay
            item.dueTimeMinutes = dueMinutes
            item.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
            item.needsReview = needsReview
            if item.isCompleted != isCompleted {
                item.setCompleted(isCompleted, now: now)
            }
            item.updatedAt = now
            savedItem = item
        } else {
            let newItem = TodoItem(
                title: cleanTitle,
                dueDay: dueDay,
                dueTimeMinutes: dueMinutes,
                note: note.trimmingCharacters(in: .whitespacesAndNewlines),
                source: .manual
            )
            modelContext.insert(newItem)
            savedItem = newItem
        }

        do {
            try modelContext.save()
            ReminderScheduler.sync(savedItem)
            isSaving = false
            dismiss()
        } catch {
            modelContext.rollback()
            isSaving = false
            persistenceErrorTitle = "无法保存待办"
            persistenceErrorMessage = error.localizedDescription
        }
    }

    private func delete() {
        guard !isBusy else { return }
        guard let item else {
            dismiss()
            return
        }

        isDeleting = true
        persistenceErrorMessage = nil
        let deletedID = item.id
        modelContext.delete(item)

        do {
            try modelContext.save()
            ReminderScheduler.cancel(ids: [deletedID])
            isDeleting = false
            dismiss()
        } catch {
            modelContext.rollback()
            isDeleting = false
            persistenceErrorTitle = "无法删除待办"
            persistenceErrorMessage = error.localizedDescription
        }
    }
}
