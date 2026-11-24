import CoreML
import Foundation

actor CoreMLRawModelRunner {
    private var cachedModel: MLModel?
    private var cachedManifest: ModelManifest?

    func run(request: ExtractionRequest) throws -> (json: String, modelVersion: String) {
        let manifest = try ModelResourceLoader.loadManifest()
        let model = try loadModel(manifest: manifest)

        guard let inputName = manifest.inputFeatures["request_text"],
              let outputName = manifest.outputFeatures["json_text"],
              !inputName.contains("replace-"),
              !outputName.contains("replace-") else {
            throw ModelRuntimeError.featureNamesMissing
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let requestData = try encoder.encode(request)
        guard let requestText = String(data: requestData, encoding: .utf8) else {
            throw ModelRuntimeError.manifestInvalid
        }

        let provider = try MLDictionaryFeatureProvider(
            dictionary: [inputName: requestText as NSString]
        )
        let prediction = try model.prediction(from: provider)

        guard let json = prediction.featureValue(for: outputName)?.stringValue,
              !json.isEmpty else {
            throw ModelRuntimeError.outputMissing
        }

        return (json, manifest.modelVersion)
    }

    private func loadModel(manifest: ModelManifest) throws -> MLModel {
        if let cachedModel, cachedManifest?.modelVersion == manifest.modelVersion {
            return cachedModel
        }

        guard let modelURL = Bundle.main.url(forResource: manifest.modelName, withExtension: "mlmodelc") else {
            throw ModelRuntimeError.modelMissing
        }

        let configuration = MLModelConfiguration()
        configuration.computeUnits = .all
        let model = try MLModel(contentsOf: modelURL, configuration: configuration)
        cachedModel = model
        cachedManifest = manifest
        return model
    }
}

