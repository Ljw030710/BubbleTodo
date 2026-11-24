import Foundation
import SwiftData

enum TodoSource: String, Codable, CaseIterable {
    case manual
    case screenshot

    var displayName: String {
        switch self {
        case .manual: "手动创建"
        case .screenshot: "截图识别"
        }
    }
}

@Model
final class TodoItem: Identifiable {
    @Attribute(.unique) var id: UUID
    var title: String
    var dueDay: String?
    var dueTimeMinutes: Int?
    var note: String
    var isCompleted: Bool
    var completedAt: Date?
    var createdAt: Date
    var updatedAt: Date
    var sourceRawValue: String
    var modelVersion: String?
    var importID: UUID?
    var needsReview: Bool = false

    init(
        id: UUID = UUID(),
        title: String,
        dueDay: String? = nil,
        dueTimeMinutes: Int? = nil,
        note: String = "",
        isCompleted: Bool = false,
        completedAt: Date? = nil,
        createdAt: Date = .now,
        updatedAt: Date = .now,
        source: TodoSource = .manual,
        modelVersion: String? = nil,
        importID: UUID? = nil
    ) {
        self.id = id
        self.title = title
        self.dueDay = dueDay
        self.dueTimeMinutes = dueDay == nil ? nil : dueTimeMinutes
        self.note = note
        self.isCompleted = isCompleted
        self.completedAt = completedAt
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.sourceRawValue = source.rawValue
        self.modelVersion = modelVersion
        self.importID = importID
    }

    var source: TodoSource {
        TodoSource(rawValue: sourceRawValue) ?? .manual
    }

    func setCompleted(_ completed: Bool, now: Date = .now) {
        isCompleted = completed
        completedAt = completed ? now : nil
        updatedAt = now
    }
}

/// Receipt and items commit together, bridging disk queue delivery and SwiftData.
@Model
final class ImportReceipt {
    @Attribute(.unique) var id: UUID
    var fingerprint: String
    var createdAt: Date
    var itemCount: Int
    var wasUndone: Bool = false

    init(id: UUID, fingerprint: String, itemCount: Int) {
        self.id = id
        self.fingerprint = fingerprint
        self.itemCount = itemCount
        self.createdAt = .now
    }
}

@MainActor
enum ImportPersistence {
    static func receipt(id: UUID, in context: ModelContext) throws -> ImportReceipt? {
        try context.fetch(FetchDescriptor<ImportReceipt>(predicate: #Predicate { $0.id == id })).first
    }

    static func duplicate(fingerprint: String, in context: ModelContext) throws -> ImportReceipt? {
        try context.fetch(FetchDescriptor<ImportReceipt>(
            predicate: #Predicate { $0.fingerprint == fingerprint && !$0.wasUndone },
            sortBy: [SortDescriptor(\ImportReceipt.createdAt, order: .reverse)]
        )).first
    }

    @discardableResult
    static func save(drafts: [TodoDraft], id: UUID, fingerprint: String,
                     needsReview: Bool, in context: ModelContext) throws -> ImportReceipt {
        if let existing = try receipt(id: id, in: context) { return existing }
        let receipt = ImportReceipt(id: id, fingerprint: fingerprint, itemCount: drafts.count)
        context.insert(receipt)
        var insertedItems: [TodoItem] = []
        for draft in drafts {
            let item = TodoItem(title: draft.title.trimmingCharacters(in: .whitespacesAndNewlines),
                dueDay: draft.dueDay, dueTimeMinutes: draft.dueTimeMinutes, note: draft.note,
                source: .screenshot, modelVersion: draft.modelVersion, importID: id)
            item.needsReview = needsReview
            context.insert(item)
            insertedItems.append(item)
        }
        do {
            try context.save()
            for item in insertedItems {
                ReminderScheduler.sync(item)
            }
            return receipt
        }
        catch { context.rollback(); throw error }
    }

    static func undo(id: UUID, in context: ModelContext) throws {
        guard let receipt = try receipt(id: id, in: context), !receipt.wasUndone else { return }
        let items = try context.fetch(FetchDescriptor<TodoItem>(predicate: #Predicate { $0.importID == id }))
        let deletedIDs = items.map(\.id)
        for item in items { context.delete(item) }
        receipt.wasUndone = true
        do {
            try context.save()
            ReminderScheduler.cancel(ids: deletedIDs)
        }
        catch { context.rollback(); throw error }
    }
}
