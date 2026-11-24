import CoreGraphics
import Foundation
import Vision

enum OCRError: LocalizedError {
    case noReadableText
    case textTooLong

    var errorDescription: String? {
        switch self {
        case .noReadableText:
            "没有识别到清晰文字，请换一张更清楚的截图。"
        case .textTooLong:
            "识别文字超过 6000 字，请先裁剪截图后再试。"
        }
    }
}

actor VisionOCRService {
    private let maximumCharacterCount = 6_000

    func recognizeText(in image: CGImage) async throws -> String {
        try Task.checkCancellation()

        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["zh-Hans", "en-US"]
        request.usesLanguageCorrection = true

        let handler = VNImageRequestHandler(cgImage: image, orientation: .up, options: [:])
        try handler.perform([request])
        try Task.checkCancellation()

        let observations = (request.results ?? []).sorted { left, right in
            let verticalDifference = abs(left.boundingBox.maxY - right.boundingBox.maxY)
            if verticalDifference > 0.015 {
                return left.boundingBox.maxY > right.boundingBox.maxY
            }
            return left.boundingBox.minX < right.boundingBox.minX
        }

        let text = observations
            .compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !text.isEmpty else { throw OCRError.noReadableText }
        guard text.count <= maximumCharacterCount else { throw OCRError.textTooLong }
        return text
    }
}

