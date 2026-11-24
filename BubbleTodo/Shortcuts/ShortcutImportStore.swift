import CryptoKit
import Foundation

struct ShortcutImportPayload: Identifiable, Sendable {
    let id: UUID
    let imageData: Data
    let originalFilename: String
    let receivedAt: Date
}

enum ScreenshotFingerprint {
    static func make(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

/// Disk-backed FIFO. Reading retains jobs until the database commit is acknowledged.
actor ShortcutImportStore {
    static let shared: ShortcutImportStore = {
#if DEBUG
        if ShortcutAutoSaveDemo.isEnabled {
            let folder = ProcessInfo.processInfo.environment["BUBBLE_DEMO_QUEUE"] ?? "BubbleTodoDemoQueue"
            return ShortcutImportStore(directoryURL: FileManager.default.temporaryDirectory
                .appendingPathComponent(folder, isDirectory: true))
        }
#endif
        return ShortcutImportStore()
    }()
    static let maximumImageBytes = 30 * 1_024 * 1_024
    static let maximumPendingCount = 20
    nonisolated static let importAvailable = Notification.Name("BubbleTodo.ShortcutImportAvailable")

    private struct Record: Codable {
        let id: UUID
        let originalFilename: String
        let receivedAt: Date
        var fingerprint: String
        var paused: Bool
    }

    private struct LegacyRecord: Codable {
        let id: UUID
        let originalFilename: String
        let receivedAt: Date
    }

    private let fileManager: FileManager
    private let directoryURL: URL

    init(fileManager: FileManager = .default, directoryURL: URL? = nil) {
        self.fileManager = fileManager
        self.directoryURL = directoryURL ?? fileManager.urls(
            for: .applicationSupportDirectory, in: .userDomainMask
        ).first!.appendingPathComponent("ShortcutImports", isDirectory: true)
    }

    @discardableResult
    func enqueue(imageData: Data, originalFilename: String) async throws -> UUID {
        guard !imageData.isEmpty else { throw ShortcutImportError.emptyImage }
        guard imageData.count <= Self.maximumImageBytes else { throw ShortcutImportError.imageTooLarge }
        var records = try loadRecords()
        let hash = ScreenshotFingerprint.make(imageData)
        if let index = records.firstIndex(where: { $0.fingerprint == hash }) {
            // Re-delivery can repair an unreadable on-disk copy without creating another job.
            try imageData.write(to: imageURL(records[index].id), options: .atomic)
            records[index].paused = false
            try persist(records)
            await notify()
            return records[index].id
        }
        guard records.count < Self.maximumPendingCount else { throw ShortcutImportError.queueFull }
        let name = URL(fileURLWithPath: originalFilename).lastPathComponent
        let record = Record(id: UUID(), originalFilename: String(name.prefix(120)),
                            receivedAt: .now, fingerprint: hash, paused: false)
        try prepareDirectory()
        try imageData.write(to: imageURL(record.id), options: .atomic)
        records.append(record)
        do { try persist(records) }
        catch {
            try? fileManager.removeItem(at: imageURL(record.id))
            throw error
        }
        await notify()
        return record.id
    }

    func takePendingImport() throws -> ShortcutImportPayload? {
        let records = try loadRecords()
        guard let record = records.first(where: { !$0.paused }) else { return nil }
        do {
            let data = try Data(contentsOf: imageURL(record.id))
            guard !data.isEmpty, ScreenshotFingerprint.make(data) == record.fingerprint else {
                throw ShortcutImportError.corruptedHandoff
            }
            return ShortcutImportPayload(id: record.id, imageData: data,
                originalFilename: record.originalFilename, receivedAt: record.receivedAt)
        } catch {
            try pause(record.id)
            throw ShortcutImportError.corruptedHandoff
        }
    }

    func complete(_ id: UUID) throws {
        var records = try loadRecords()
        records.removeAll { $0.id == id }
        // Commit acknowledgement first; cleanup failure cannot recreate a finished job.
        try persist(records)
        try? fileManager.removeItem(at: imageURL(id))
    }

    func pause(_ id: UUID) throws {
        var records = try loadRecords()
        guard let index = records.firstIndex(where: { $0.id == id }) else { return }
        records[index].paused = true
        try persist(records)
    }

    func resumeAll() throws {
        var records = try loadRecords()
        for index in records.indices { records[index].paused = false }
        try persist(records)
    }

    func pendingCount() throws -> Int { try loadRecords().count }

    private var indexURL: URL { directoryURL.appendingPathComponent("queue-v2.json") }
    private func imageURL(_ id: UUID) -> URL {
        directoryURL.appendingPathComponent("\(id.uuidString).image")
    }

    private func prepareDirectory() throws {
        try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
    }

    private func persist(_ records: [Record]) throws {
        try prepareDirectory()
        try JSONEncoder().encode(records).write(to: indexURL, options: .atomic)
    }

    private func loadRecords() throws -> [Record] {
        if fileManager.fileExists(atPath: indexURL.path) {
            return try JSONDecoder().decode([Record].self, from: Data(contentsOf: indexURL))
        }
        let legacyURL = directoryURL.appendingPathComponent("pending-import.json")
        guard fileManager.fileExists(atPath: legacyURL.path) else { return [] }
        let legacy = try JSONDecoder().decode(LegacyRecord.self, from: Data(contentsOf: legacyURL))
        let oldImageURL = directoryURL.appendingPathComponent("pending-image.data")
        let data = try Data(contentsOf: oldImageURL)
        let record = Record(id: legacy.id, originalFilename: legacy.originalFilename,
                            receivedAt: legacy.receivedAt,
                            fingerprint: ScreenshotFingerprint.make(data), paused: false)
        try data.write(to: imageURL(record.id), options: .atomic)
        try persist([record])
        try? fileManager.removeItem(at: legacyURL)
        try? fileManager.removeItem(at: oldImageURL)
        return [record]
    }

    private func notify() async {
        await MainActor.run {
            NotificationCenter.default.post(name: Self.importAvailable, object: nil)
        }
    }
}

enum ShortcutImportError: LocalizedError {
    case emptyImage, imageTooLarge, couldNotStoreImage, corruptedHandoff, queueFull

    var errorDescription: String? {
        switch self {
        case .emptyImage: "快捷指令没有传入可读取的截图。"
        case .imageTooLarge: "这张截图超过 30 MB，请换一张后重试。"
        case .couldNotStoreImage: "截图暂时无法交给泡泡待办，请重试。"
        case .corruptedHandoff: "有一张截图无法读取，已保留并暂停；其他截图仍可继续处理。"
        case .queueFull: "已有 20 张截图等待处理，请先打开泡泡待办完成导入。"
        }
    }
}
