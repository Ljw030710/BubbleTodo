import Foundation
import CoreGraphics

enum Q8Error: LocalizedError {
    case weights, image, clock, runtime, tooLong, invalid
    var errorDescription: String? {
        switch self {
        case .weights: "本地模型文件缺失或无法载入。请在设置中重新下载模型。"
        case .image: "无法读取截图，请换一张清晰的聊天截图。"
        case .clock: "请检查对话和截图时间。对话应早于或等于截图时间，截图不能晚于现在。"
        case .runtime: "本机识别未完成，请关闭其他大内存应用再试。"
        case .tooLong: "截图内容或结果过长，请裁剪到相关的几条消息再试。"
        case .invalid: "未得到完整的待办列表，请检查截图或缩小识别范围。"
        }
    }
}

struct Q8Weights: Sendable {
    let language: URL
    let vision: URL
    static var version: String { Q8Store.active?.package.label ?? Q8Package.initial.label }
    static func locate(in directory: URL? = Q8Store.active?.directory) throws -> Self {
        guard let directory else { throw Q8Error.weights }
        let active = Q8Store.active
        let package = (active?.directory == directory ? active?.package : nil) ?? Q8Package.initial
        return try package.locate(in: directory)
    }
}

struct Q8Result: Sendable {
    let drafts: [TodoDraft]
    let route: String
    let filtered: Int
    let seconds: Double
    let unknownTime: Bool
    let cancellationMentioned: Bool
    let ocrAvailable: Bool

    var summary: String {
        let elapsed = String(format: "%.1f", seconds)
        var message = "本机识别 · \(route) · \(elapsed) 秒"
        if filtered > 0 { message += "\n已移除 \(filtered) 条过期事项。" }
        if unknownTime { message += "\n对话时间未确认，未设置日期和提醒。请手动核对。" }
        if !ocrAvailable { message += "\n文字核对不可用，请对照原图检查。" }
        if cancellationMentioned { message += "\n可能有取消或转交，请只勾选仍由你负责的事项。" }
        return message
    }
}

// The only concurrent access is the atomic cancellation flag. The task retains the
// handle through the synchronous C call, including the cancellation handler.
private final class Q8Job: @unchecked Sendable {
    let handle: OpaquePointer
    init() throws {
        guard let value = btq8_create() else { throw Q8Error.runtime }
        handle = value
    }
    func cancel() { btq8_cancel(handle) }
    deinit { btq8_destroy(handle) }
}

actor Q8Engine {
    static let shared = Q8Engine()

    func probe(_ weights: Q8Weights) throws {
        switch btq8_probe(weights.language.path, weights.vision.path) {
        case 0: return
        case 2: throw Q8Error.weights
        default: throw Q8Error.runtime
        }
    }

    func prepare(image: CGImage) throws -> Q8Frame {
        try Task.checkCancellation()
        return try Q8Frame(image)
    }

    func extract(frame: Q8Frame, clock: Q8Clock, group: Bool,
                 directory: URL? = Q8Store.active?.directory) async throws -> Q8Result {
        let job = try Q8Job()
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            let weights = try Q8Weights.locate(in: directory)
            let prompt = try clock.prompt(group: group)
            let start = ProcessInfo.processInfo.systemUptime
            let data = try Self.generate(frame: frame, weights: weights, prompt: prompt, handle: job.handle)
            try Task.checkCancellation()
            let seconds = ProcessInfo.processInfo.systemUptime - start
            return try Self.reconcile(data, lines: frame.lines, clock: clock, seconds: seconds,
                                      cancelled: frame.cancellationMentioned, ocr: frame.ocrAvailable)
        } onCancel: { job.cancel() }
    }

    static func generate(frame: Q8Frame, weights: Q8Weights, prompt: String,
                         handle: OpaquePointer) throws -> Data {
        var output = [CChar](repeating: 0, count: 16384)
        let capacity = output.count
        let status = frame.pixels.withUnsafeBufferPointer { bytes in
            btq8_run(handle, weights.language.path, weights.vision.path, prompt, bytes.baseAddress,
                     bytes.count, Int32(frame.width), Int32(frame.height), &output, capacity)
        }
        switch status {
        case 0: return Data(output.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) })
        case 1: throw CancellationError()
        case 2: throw Q8Error.weights
        case 4: throw Q8Error.image
        case 5: throw Q8Error.tooLong
        default: throw Q8Error.runtime
        }
    }

    static func reconcile(_ data: Data, lines: [Q8Line], clock: Q8Clock, seconds: Double = 0,
                          cancelled: Bool = false, ocr: Bool = true) throws -> Q8Result {
        let version = Q8Weights.version
        func valid(_ data: Data) throws -> [TodoDraft] {
            let items = try StrictModelOutputDecoder.decode(data, modelVersion: version)
            var seen = Set<[String]>()
            for item in items {
                let key = [item.title, item.dueDay ?? "", String(item.dueTimeMinutes ?? -1)]
                guard seen.insert(key).inserted else { throw Q8Error.invalid }
            }
            return items
        }
        let raw = try? valid(data)
        var selection = data
        var route = "模型提取"
        if let proof = Q8Evidence.collect(lines, clock: clock), raw?.contains(where: { !$0.note.isEmpty }) != true {
            if let raw, raw.count == proof.count, raw.allSatisfy({ row in
                proof.contains { $0.title == row.title && $0.dueDay == row.dueDay && $0.dueTimeMinutes == row.dueTimeMinutes }
            }) {
                route = "文字核对一致"
            } else {
                let rows = proof.map { d in
                    ["title": d.title, "date": d.dueDay ?? "", "time": d.dueTimeMinutes.map(TodoDate.displayTime) ?? "", "note": ""]
                }
                selection = try JSONSerialization.data(withJSONObject: ["items": rows])
                route = "按气泡文字修正"
            }
        } else if raw == nil { throw Q8Error.invalid }
        let all = try valid(selection)
        let drafts: [TodoDraft]
        if clock.anchor == nil {
            // An unconfirmed chat date never becomes an invented deadline.
            drafts = all.map { TodoDraft(title: $0.title, note: $0.note, modelVersion: version) }
        } else {
            let kept = try CaptureExpiry.filter(selection, importedAt: clock.imported, zone: clock.zone, reliable: true)
            drafts = try valid(kept)
        }
        return Q8Result(drafts: drafts, route: route, filtered: all.count - drafts.count,
                        seconds: seconds, unknownTime: clock.anchor == nil,
                        cancellationMentioned: cancelled, ocrAvailable: ocr)
    }
}
