import SwiftData
import SwiftUI

struct TimelineView: View {
    var pendingImportCount = 0
    var onResumeImports: () -> Void = {}
    var debugReimport: (() -> Void)? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \TodoItem.createdAt, order: .reverse) private var items: [TodoItem]
    @Query(sort: \ImportReceipt.createdAt, order: .reverse) private var imports: [ImportReceipt]
    @AppStorage("showCompletedItems") private var showCompletedItems = true

    @State private var showingNewTodo = false
    @State private var showingImport = false
    @State private var showingSettings = false
    @State private var editingItem: TodoItem?
    @State private var undoItem: TodoItem?
    @State private var undoPreviousState = false
    @State private var deletedSnapshot: DeletedTodoSnapshot?
    @State private var saveError: String?
    @State private var undoImportID: UUID?

    private var sections: [TodoTimelineSection] {
        TodoTimelineSection.build(from: items, showCompleted: showCompletedItems)
    }

    private var todayCount: Int {
        let today = TodoDate.dayString(from: .now)
        return items.count { !$0.isCompleted && $0.dueDay == today }
    }

    private var weekCount: Int {
        let calendar = Calendar.current
        guard let week = calendar.dateInterval(of: .weekOfYear, for: .now) else { return 0 }

        return items.count { item in
            guard !item.isCompleted,
                  let day = item.dueDay,
                  let date = TodoDate.date(from: day, calendar: calendar) else {
                return false
            }
            return week.contains(date)
        }
    }

    var body: some View {
        List {
            if pendingImportCount > 0 {
                HStack {
                    Text("有 \(pendingImportCount) 张截图尚未完成")
                        .font(.footnote)
                    Spacer()
                    Button("继续处理", action: onResumeImports)
                        .buttonStyle(.borderless)
                        .frame(minHeight: 44)
                }
                .brandCard(padding: 12)
                .timelineListRow(top: 14, bottom: 10)
            }

            header
                .timelineListRow(top: pendingImportCount > 0 ? 6 : 14, bottom: 14)

            if items.isEmpty {
                emptyState
                    .timelineListRow(top: 6, bottom: 24)
            } else {
                if !items.contains(where: { !$0.isCompleted }) {
                    allCompletedState
                        .timelineListRow(top: 4, bottom: 14)
                }

                ForEach(sections) { section in
                    timelineSectionHeader(section)
                        .timelineListRow(top: 10, bottom: 6)

                    ForEach(Array(section.items.enumerated()), id: \.element.id) { index, item in
                        timelineItemRow(item, showsDay: ["overdue", "completed"].contains(section.id),
                                        isLastInSection: index == section.items.count - 1)
                            .timelineListRow(top: 6, bottom: index == section.items.count - 1 ? 14 : 6)
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollIndicators(.hidden)
        .environment(\.defaultMinListRowHeight, 1)
        .bubblePage()
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bottomActions
        }
        .sheet(isPresented: $showingNewTodo) {
            TodoEditorView(item: nil)
        }
        .sheet(item: $editingItem) { item in
            TodoEditorView(item: item)
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView()
        }
        .fullScreenCover(isPresented: $showingImport) {
            ImportFlowView()
        }
        .alert("无法保存更改", isPresented: Binding(
            get: { saveError != nil },
            set: { if !$0 { saveError = nil } }
        )) {
            Button("好", role: .cancel) { saveError = nil }
        } message: {
            Text(saveError ?? "本次更改没有保存，请重试。")
        }
        .confirmationDialog("撤销本次导入？", isPresented: Binding(
            get: { undoImportID != nil },
            set: { if !$0 { undoImportID = nil } }
        )) {
            Button("撤销本次导入", role: .destructive) {
                guard let id = undoImportID else { return }
                do {
                    try ImportPersistence.undo(id: id, in: modelContext)
                    undoItem = nil
                    deletedSnapshot = nil
                }
                catch { presentSaveError(error) }
                undoImportID = nil
            }
            .accessibilityIdentifier("confirmUndoImport")
            Button("取消", role: .cancel) { undoImportID = nil }
        } message: {
            Text("会删除这一批导入的待办及其编辑，其他待办不受影响。")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                Text(todayHeader)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.bubbleMuted)

                Spacer()

                BubbleTopButton(title: "设置", icon: "gearshape") {
                    showingSettings = true
                }
            }
            .bubbleTopBar()

            Text("泡泡待办")
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .accessibilityAddTraits(.isHeader)

            AdaptiveRow(spacing: 9) {
                BubblePill(text: "今天 \(todayCount) 项", color: .accentCyan.opacity(0.72))
                BubblePill(text: "本周 \(weekCount) 项", color: .accentPurple.opacity(0.34))
            }
            .accessibilityElement(children: .combine)
        }
    }

    private var todayHeader: String {
        Date.now.formatted(
            .dateTime
                .locale(.autoupdatingCurrent)
                .month()
                .day()
                .weekday(.wide)
        )
    }

    private func timelineSectionHeader(_ section: TodoTimelineSection) -> some View {
        HStack(spacing: 12) {
            Circle()
                .fill(section.id == "overdue" ? Color.bubbleDanger : Color.brandYellow)
                .frame(width: 13, height: 13)
                .overlay {
                    Circle().stroke(Color.brandCream, lineWidth: 3)
                }
                .frame(width: 22, height: 22)

            Text(section.title)
                .font(.title3.weight(.bold))
                .foregroundStyle(section.id == "overdue" ? Color.bubbleDanger : Color.bubbleInk)
                .accessibilityAddTraits(.isHeader)
        }
        .background(alignment: .leading) {
            Rectangle()
                .fill(Color.brandYellow.opacity(0.62))
                .frame(width: 2)
                .padding(.leading, 10)
                .padding(.top, 18)
                .padding(.bottom, -10)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
    }

    private func timelineItemRow(_ item: TodoItem, showsDay: Bool, isLastInSection: Bool) -> some View {
        TimelineTaskCard(item: item, showsDay: showsDay) {
            toggleCompletion(item)
        } open: {
            editingItem = item
        }
        .padding(.leading, 34)
        .background(alignment: .leading) {
            Rectangle()
                .fill(Color.brandYellow.opacity(0.62))
                .frame(width: 2)
                .padding(.leading, 10)
                .padding(.top, -8)
                .padding(.bottom, isLastInSection ? 0 : -8)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                delete(item)
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                toggleCompletion(item)
            } label: {
                Label(
                    item.isCompleted ? "未完成" : "完成",
                    systemImage: item.isCompleted ? "arrow.uturn.backward" : "checkmark"
                )
            }
            .tint(.successGreen)
        }
        .accessibilityAction(named: "删除") {
            delete(item)
        }
        .contextMenu {
            Button {
                editingItem = item
            } label: {
                Label("编辑", systemImage: "pencil")
            }
            Button(role: .destructive) {
                delete(item)
            } label: {
                Label("删除", systemImage: "trash")
            }
            if let id = item.importID,
               imports.contains(where: { $0.id == id && !$0.wasUndone }) {
                Button("撤销这批导入", role: .destructive) { undoImportID = id }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 18) {
            BubbleMascotIllustration(compact: true)
                .padding(.top, -10)
                .padding(.bottom, -16)

            Text("时间轴还是空的")
                .font(.title2.weight(.bold))

            Text("选择一张聊天截图，本机会把明确的约定整理成待办；保存前由你逐条确认。")
                .font(.body)
                .foregroundStyle(Color.bubbleMuted)
                .multilineTextAlignment(.center)
                .lineSpacing(3)

            Button("手动新建一条") {
                showingNewTodo = true
            }
            .buttonStyle(.borderless)
            .font(.subheadline.weight(.bold))
            .foregroundStyle(Color.brandAccent)
            .frame(minHeight: 44)
        }
        .frame(maxWidth: .infinity)
        .brandCard(padding: 20)
    }

    private var allCompletedState: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(Color.accentCyan.opacity(0.65))
                Image(systemName: "checkmark")
                    .font(.headline.weight(.black))
            }
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 3) {
                Text("所有待办都完成了")
                    .font(.headline)
                Text(showCompletedItems ? "完成记录保留在下方。" : "可在设置中重新显示完成记录。")
                    .font(.subheadline)
                    .foregroundStyle(Color.bubbleMuted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .brandCard()
    }

    private var bottomActions: some View {
        VStack(spacing: 10) {
#if DEBUG
            if let debugReimport {
                Button("再次导入演示截图", action: debugReimport)
                    .font(.footnote)
                    .frame(minHeight: 44)
            }
#endif
            if let latest = imports.first(where: { receipt in
                !receipt.wasUndone && items.contains(where: { $0.importID == receipt.id })
            }) {
                Button("撤销最近一次导入") { undoImportID = latest.id }
                    .font(.footnote)
                    .frame(minHeight: 44)
            }
            if deletedSnapshot != nil {
                HStack(spacing: 12) {
                    Text("已删除待办")
                        .font(.subheadline)
                    Spacer()
                    Button("撤销", action: undoDelete)
                        .font(.subheadline.bold())
                        .foregroundStyle(Color.brandAccent)
                }
                .brandCard(padding: 12)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if undoItem != nil {
                HStack(spacing: 12) {
                    Text(undoPreviousState ? "已恢复完成状态" : "已标记完成")
                        .font(.subheadline)
                    Spacer()
                    Button("撤销", action: undoCompletion)
                        .font(.subheadline.bold())
                        .foregroundStyle(Color.brandAccent)
                }
                .brandCard(padding: 12)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            Button {
                showingImport = true
            } label: {
                Label("从聊天截图生成", systemImage: "photo.badge.plus")
            }
            .buttonStyle(PrimaryActionButtonStyle())

            if !items.isEmpty {
                Button("手动新建") {
                    showingNewTodo = true
                }
                .font(.footnote.weight(.bold))
                .foregroundStyle(Color.bubbleMuted)
                .frame(minHeight: 34)
            }
        }
        // Pinned over the list, so it must leave room for the todos themselves.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.horizontal, BubbleLayout.pagePadding)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(Color.brandCream)
    }

    private func toggleCompletion(_ item: TodoItem) {
        let previous = item.isCompleted
        let didSave = withAnimation(interactionAnimation) {
            item.setCompleted(!previous)
            do {
                try modelContext.save()
                deletedSnapshot = nil
                undoPreviousState = previous
                undoItem = item
                return true
            } catch {
                modelContext.rollback()
                presentSaveError(error)
                return false
            }
        }

        guard didSave else { return }
        ReminderScheduler.sync(item)

        let id = item.id
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            if undoItem?.id == id {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) {
                    undoItem = nil
                }
            }
        }
    }

    private func undoCompletion() {
        guard let undoItem else { return }

        withAnimation(interactionAnimation) {
            undoItem.setCompleted(undoPreviousState)
            do {
                try modelContext.save()
                ReminderScheduler.sync(undoItem)
                self.undoItem = nil
            } catch {
                modelContext.rollback()
                presentSaveError(error)
            }
        }
    }

    private func delete(_ item: TodoItem) {
        let snapshot = DeletedTodoSnapshot(item: item)
        let didDelete = withAnimation(reduceMotion ? nil : .default) {
            modelContext.delete(item)
            do {
                try modelContext.save()
                ReminderScheduler.cancel(ids: [snapshot.id])
                undoItem = nil
                deletedSnapshot = snapshot
                return true
            } catch {
                modelContext.rollback()
                presentSaveError(error)
                return false
            }
        }

        guard didDelete else { return }

        let id = snapshot.id
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if deletedSnapshot?.id == id {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) {
                    deletedSnapshot = nil
                }
            }
        }
    }

    private func undoDelete() {
        guard let snapshot = deletedSnapshot else { return }

        withAnimation(interactionAnimation) {
            let restored = snapshot.makeItem()
            modelContext.insert(restored)
            do {
                try modelContext.save()
                ReminderScheduler.sync(restored)
                deletedSnapshot = nil
            } catch {
                modelContext.rollback()
                presentSaveError(error)
            }
        }
    }

    private func presentSaveError(_ error: Error) {
        saveError = "本次更改没有保存，请重试。\n\(error.localizedDescription)"
    }

    private var interactionAnimation: Animation? {
        reduceMotion ? nil : .easeInOut(duration: 0.22)
    }
}

private struct DeletedTodoSnapshot: Identifiable {
    let id: UUID
    let title: String
    let dueDay: String?
    let dueTimeMinutes: Int?
    let note: String
    let isCompleted: Bool
    let completedAt: Date?
    let createdAt: Date
    let source: TodoSource
    let modelVersion: String?
    let importID: UUID?
    let needsReview: Bool

    init(item: TodoItem) {
        id = item.id
        title = item.title
        dueDay = item.dueDay
        dueTimeMinutes = item.dueTimeMinutes
        note = item.note
        isCompleted = item.isCompleted
        completedAt = item.completedAt
        createdAt = item.createdAt
        source = item.source
        modelVersion = item.modelVersion
        importID = item.importID
        needsReview = item.needsReview
    }

    func makeItem(now: Date = .now) -> TodoItem {
        let restored = TodoItem(
            id: id,
            title: title,
            dueDay: dueDay,
            dueTimeMinutes: dueTimeMinutes,
            note: note,
            isCompleted: isCompleted,
            completedAt: completedAt,
            createdAt: createdAt,
            updatedAt: now,
            source: source,
            modelVersion: modelVersion,
            importID: importID
        )
        restored.needsReview = needsReview
        return restored
    }
}

private extension View {
    func timelineListRow(top: CGFloat, bottom: CGFloat) -> some View {
        listRowInsets(
            EdgeInsets(
                top: top,
                leading: BubbleLayout.pagePadding,
                bottom: bottom,
                trailing: BubbleLayout.pagePadding
            )
        )
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
    }
}

private struct TimelineTaskCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let item: TodoItem
    /// Sections that mix several days need the date next to the time.
    let showsDay: Bool
    let toggle: () -> Void
    let open: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button(action: toggle) {
                ZStack {
                    Circle()
                        .stroke(item.isCompleted ? Color.completedGray : Color.brandYellow, lineWidth: 2.5)
                    if item.isCompleted {
                        Circle().fill(Color.completedGray)
                        Image(systemName: "checkmark")
                            .font(.caption2.weight(.black))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 25, height: 25)
                .contentTransition(reduceMotion ? .opacity : .symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .frame(minWidth: 44, minHeight: 44)
            .accessibilityLabel(item.isCompleted ? "恢复未完成，\(item.title)" : "标记完成，\(item.title)")

            Button(action: open) {
                VStack(alignment: .leading, spacing: 7) {
                    titleLayout {
                        Text(item.title)
                            .font(.body.weight(.bold))
                            .foregroundStyle(item.isCompleted ? Color.completedGray : Color.bubbleInk)
                            .strikethrough(item.isCompleted)
                            .multilineTextAlignment(.leading)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        dueLayout {
                            if showsDay, let day = item.dueDay {
                                Text(TodoDate.compactDay(day))
                                    .font(.caption.weight(.semibold))
                            }
                            Text(timeText)
                                .font(.subheadline.weight(.bold).monospacedDigit())
                        }
                        .fixedSize()
                        .foregroundStyle(item.isCompleted ? Color.completedGray : Color.bubbleInk)
                    }

                    if !item.note.isEmpty {
                        Text(item.note)
                            .font(.subheadline)
                            .foregroundStyle(Color.bubbleMuted)
                            .multilineTextAlignment(.leading)
                            .lineLimit(2)
                    }
                    if item.needsReview {
                        Label("待核对", systemImage: "exclamationmark.circle")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.bubbleWarning)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("打开编辑")
            .accessibilityIdentifier(item.needsReview ? "todoNeedsReview" : "todoReviewed")
        }
        .brandCard(padding: 14)
    }

    // At accessibility sizes the date moves below the title, so neither squeezes the other.
    private var titleLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 10))
    }

    private var dueLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(VStackLayout(alignment: .trailing, spacing: 2))
    }

    private var timeText: String {
        if let minutes = item.dueTimeMinutes {
            return TodoDate.displayTime(minutes)
        }
        return item.dueDay == nil ? "待定" : "全天"
    }
}

#Preview {
    NavigationStack {
        TimelineView()
    }
    .modelContainer(for: [TodoItem.self, ImportReceipt.self], inMemory: true)
}
