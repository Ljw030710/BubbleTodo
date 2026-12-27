// Offline packaging utility. Keep the private key outside this project and the web root.
// Usage: xcrun swift sign-update.swift <private-key-file> <revision> <release-directory>
import CryptoKit
import Foundation

struct Entry: Encodable {
    let name: String
    let bytes: Int64
    let sha256: String
}
struct Release: Encodable {
    let revision: Int
    let files: [Entry]
}

guard CommandLine.arguments.count == 4, let revision = Int(CommandLine.arguments[2]), revision >= 2 else {
    print("Usage: xcrun swift sign-update.swift <32-byte Ed25519 key file> <revision >= 2> <directory>")
    exit(2)
}
let privateKey = try Curve25519.Signing.PrivateKey(rawRepresentation:
    Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
let directory = URL(fileURLWithPath: CommandLine.arguments[3], isDirectory: true)
let names = ["v4-Q8_0.gguf", "mmproj-MiniCPM-V-4_7-1B-Q8_0.gguf"]
let entries = try names.map { name in
    let file = try FileHandle(forReadingFrom: directory.appendingPathComponent(name))
    defer { try? file.close() }
    var hash = SHA256()
    var count: Int64 = 0
    while let bytes = try file.read(upToCount: 1 << 20), !bytes.isEmpty {
        hash.update(data: bytes)
        count += Int64(bytes.count)
    }
    guard count > 0 else { throw CocoaError(.fileReadCorruptFile) }
    return Entry(name: name, bytes: count, sha256: hash.finalize().map { String(format: "%02x", $0) }.joined())
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
let payload = try encoder.encode(Release(revision: revision, files: entries))
let signature = try privateKey.signature(for: payload)
let index = try encoder.encode(["payload": payload, "signature": signature])
try index.write(to: directory.appendingPathComponent("current.json"), options: .withoutOverwriting)
print("Q8Source.updateKey =", privateKey.publicKey.rawRepresentation.base64EncodedString())
