import Foundation
import CryptoKit

struct Q8Asset: Codable, Equatable, Sendable {
    let name: String
    let bytes: Int64
    let sha256: String

    func matches(_ url: URL) -> Bool {
        guard let info = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey])
        else { return false }
        return info.isRegularFile == true && info.isSymbolicLink != true && info.fileSize == Int(bytes)
    }

    func verify(_ url: URL) throws {
        guard matches(url) else { throw DeliveryError.corrupt }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        var hash = SHA256()
        while let data = try file.read(upToCount: 1 << 20), !data.isEmpty {
            try Task.checkCancellation()
            hash.update(data: data)
        }
        guard hash.finalize().map({ String(format: "%02x", $0) }).joined() == sha256 else {
            throw DeliveryError.corrupt
        }
    }
}

// Fixed architecture and filenames. New revisions may replace the weights, never the runtime.
struct Q8Package: Codable, Equatable, Sendable {
    let revision: Int
    let files: [Q8Asset]
    var total: Int64 { files.reduce(0) { $0 + $1.bytes } }
    var label: String { "MiniCPM-V 4.7 1B · V4 Q8" + (revision > 1 ? " · r\(revision)" : "") }
    static let initial = Self(revision: 1, files: [
        Q8Asset(name: "v4-Q8_0.gguf", bytes: 1_081_517_984,
                sha256: "ec17e1f2c5cb2c6e37b894e1e56b55d08997f1c789ad226501baf82f73f9a8f4"),
        Q8Asset(name: "mmproj-MiniCPM-V-4_7-1B-Q8_0.gguf", bytes: 727_970_976,
                sha256: "0a76d218caf9870a36da7592568cc6c79f9fa9051daded980e017e0df931be9a")
    ])

    func locate(in directory: URL) throws -> Q8Weights {
        guard validLayout else { throw DeliveryError.metadata }
        let paths = files.map { directory.appendingPathComponent($0.name) }
        guard zip(files, paths).allSatisfy({ $0.matches($1) }) else { throw Q8Error.weights }
        return Q8Weights(language: paths[0], vision: paths[1])
    }

    var validLayout: Bool {
        revision > 0 && files.map(\.name) == Self.initial.files.map(\.name) &&
        files.allSatisfy { (1...4_000_000_000).contains($0.bytes) &&
            $0.sha256.count == 64 && $0.sha256.allSatisfy(\.isHexDigit) }
    }

    func url(at base: URL, for asset: Q8Asset) -> URL {
        let folder = revision == 1 ? base : base.appendingPathComponent("r\(revision)")
        return folder.appendingPathComponent(asset.name)
    }

    // An update index contains base64-encoded exact JSON bytes and an Ed25519 signature.
    static func update(_ data: Data, publicKey: Data) throws -> Self {
        struct Envelope: Decodable { let payload: Data; let signature: Data }
        guard data.count <= 16_384,
              let index = try? JSONDecoder().decode(Envelope.self, from: data),
              let key = try? Curve25519.Signing.PublicKey(rawRepresentation: publicKey),
              key.isValidSignature(index.signature, for: index.payload),
              let release = try? JSONDecoder().decode(Self.self, from: index.payload),
              release.validLayout else { throw DeliveryError.metadata }
        return release
    }
}

enum DeliveryError: LocalizedError {
    case metadata, corrupt, space(Int64), address, server(Int), unsupported, missingKey
    var errorDescription: String? {
        switch self {
        case .metadata: "模型清单无效或签名不匹配，未切换模型。"
        case .corrupt: "模型文件不完整或校验失败，请重试。已校验的文件可以继续使用。"
        case .space(let needed): "存储空间不足，请预留至少 \(Q8Store.size(needed)) 可用空间后重试。"
        case .address: "请设置可用的 HTTPS 模型目录地址。"
        case .server(let code): "模型服务返回 \(code)，请检查下载地址后重试。"
        case .unsupported: "设备可用内存不足，无法初始化模型。请关闭其他应用后重试。"
        case .missingKey: "此版本还未配置更新公钥，当前模型可以继续使用。"
        }
    }
}

struct Q8Slot: Codable, Equatable, Sendable {
    let id: UUID
    let package: Q8Package
    var directory: URL { Q8Store.root.appendingPathComponent(id.uuidString, isDirectory: true) }
    func path(_ file: Q8Asset) -> URL { directory.appendingPathComponent(file.name) }
    var resumeURL: URL { directory.appendingPathComponent("transfer.resume") }

    func stamp() throws -> [Date] {
        _ = try package.locate(in: directory)
        return try package.files.map {
            let info = try path($0).resourceValues(forKeys: [.contentModificationDateKey])
            guard let date = info.contentModificationDate else { throw DeliveryError.corrupt }
            return date
        }
    }

    func verifyAll() throws -> Q8Weights {
        let weights = try package.locate(in: directory)
        for file in package.files { try file.verify(path(file)) }
        return weights
    }
}

enum Q8Store {
    static let root = URL.applicationSupportDirectory.appending(path: "Q8Models", directoryHint: .isDirectory)
    static let receipt = root.appendingPathComponent("installed.json")
    static let pending = root.appendingPathComponent("pending.json")
    static func size(_ bytes: Int64) -> String {
        if bytes >= 1_000_000_000 { return String(format: "%.2f GB", Double(bytes) / 1e9) }
        return String(format: "%.0f MB", Double(bytes) / 1e6)
    }
    struct Installation: Codable {
        let active: Q8Slot
        let dates: [Date]
        let previous: Q8Slot?
    }
    struct Plan: Codable {
        let slot: Q8Slot
        let source: URL
        let wifiOnly: Bool
        var paused: Bool
        var received: Int64? = nil
        // Optional for pending downloads saved by the previous app version.
        var switchedToHF: Bool? = nil
        func save() throws { try JSONEncoder().encode(self).write(to: pending, options: .atomic) }
    }
    static var installation: Installation? {
        guard let bytes = try? Data(contentsOf: receipt),
              let result = try? JSONDecoder().decode(Installation.self, from: bytes),
              result.active.package.validLayout else { return nil }
        return result
    }
    static var active: Q8Slot? { installation?.active }
    static var plan: Plan? {
        guard let bytes = try? Data(contentsOf: pending),
              let plan = try? JSONDecoder().decode(Plan.self, from: bytes),
              plan.slot.package.validLayout, plan.slot.id != active?.id else { return nil }
        return plan
    }
    static func prepare() throws {
        var url = root
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        var keys = URLResourceValues()
        keys.isExcludedFromBackup = true
        try url.setResourceValues(keys)
    }
    static func checkSpace(_ bytes: Int64, available: Int64?) throws {
        let required = bytes + 256_000_000
        if let available, available < required { throw DeliveryError.space(required) }
    }
    static func activate(_ slot: Q8Slot, keep: Q8Slot?) throws {
        let next = Installation(active: slot, dates: try slot.stamp(), previous: keep)
        try JSONEncoder().encode(next).write(to: receipt, options: .atomic)
        try? FileManager.default.removeItem(at: pending)
        // Never remove a candidate until the new receipt has been committed.
        for item in (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [] {
            guard let id = UUID(uuidString: item.lastPathComponent), id != slot.id, id != keep?.id else { continue }
            try? FileManager.default.removeItem(at: item)
        }
    }
}
