import Foundation

enum AnchorSource: String, Encodable, Sendable {
    case visibleChatTimestamp = "visible_chat_timestamp"
    case userConfirmed = "user_confirmed"
    case photoMetadata = "photo_metadata"
    case importFallback = "import_fallback"
}

struct ExtractionRequest: Encodable, Sendable {
    let contractVersion: String
    let conversationAnchorDatetime: String?
    let anchorSource: AnchorSource
    let anchorReliable: Bool
    let importedAt: String
    let timezone: String
    let locale: String
    let imageCount: Int
    let ocrText: String

    enum CodingKeys: String, CodingKey {
        case contractVersion = "contract_version"
        case conversationAnchorDatetime = "conversation_anchor_datetime"
        case anchorSource = "anchor_source"
        case anchorReliable = "anchor_reliable"
        case importedAt = "imported_at"
        case timezone
        case locale
        case imageCount = "image_count"
        case ocrText = "ocr_text"
    }
}

struct ModelOutput: Decodable, Sendable {
    let items: [ModelOutputItem]
}

struct ModelOutputItem: Decodable, Sendable {
    let title: String
    let date: String?
    let time: String?
    let note: String?
}

struct ModelManifest: Decodable, Sendable {
    let modelName: String
    let modelVersion: String
    let inputContractVersion: String
    let outputContractVersion: String
    let maximumOcrCharacters: Int
    let maximumImageCount: Int
    let inputFeatures: [String: String]
    let outputFeatures: [String: String]
}

enum ModelRuntimeError: LocalizedError, Sendable {
    case manifestMissing
    case manifestInvalid
    case modelMissing
    case featureNamesMissing
    case outputMissing

    var errorDescription: String? {
        switch self {
        case .manifestMissing:
            "本地模型尚未安装。"
        case .manifestInvalid:
            "模型清单仍有占位值或格式不正确。"
        case .modelMissing:
            "找不到已编译的 TodoExtractor 模型。"
        case .featureNamesMissing:
            "模型输入或输出名称与清单不一致。"
        case .outputMissing:
            "模型没有返回 JSON 文本。"
        }
    }
}

enum ModelResourceLoader {
    static let defaultMaximumOcrCharacters = 6_000

    static func loadManifest(bundle: Bundle = .main) throws -> ModelManifest {
        guard let url = bundle.url(forResource: "model_manifest", withExtension: "json") else {
            throw ModelRuntimeError.manifestMissing
        }
        let data = try Data(contentsOf: url)
        return try loadManifest(from: data)
    }

    static func loadManifest(from data: Data) throws -> ModelManifest {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let manifest = try decoder.decode(ModelManifest.self, from: data)

        guard !manifest.modelVersion.contains("replace-"),
              manifest.inputContractVersion.hasPrefix("1."),
              manifest.outputContractVersion.hasPrefix("1."),
              (1...20_000).contains(manifest.maximumOcrCharacters),
              manifest.maximumImageCount >= 1 else {
            throw ModelRuntimeError.manifestInvalid
        }
        return manifest
    }

    static var maximumOcrCharacters: Int {
        (try? loadManifest().maximumOcrCharacters) ?? defaultMaximumOcrCharacters
    }

    static var statusText: String {
        do {
            let manifest = try loadManifest()
            guard Bundle.main.url(forResource: manifest.modelName, withExtension: "mlmodelc") != nil else {
                return "模型清单已加入，但模型文件缺失"
            }
            return "已安装 · \(manifest.modelVersion)"
        } catch ModelRuntimeError.manifestMissing {
            return "尚未接入（当前使用人工确认降级）"
        } catch {
            return "配置异常：\(error.localizedDescription)"
        }
    }
}

