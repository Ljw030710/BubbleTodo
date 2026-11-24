import CoreGraphics
import Foundation
import Vision

enum OCRError: LocalizedError, Sendable {
    case noReadableText
    case textTooLong(Int)

    var errorDescription: String? {
        switch self {
        case .noReadableText:
            "没有识别到清晰文字，请换一张更清楚的截图。"
        case .textTooLong(let limit):
            "识别文字超过 \(limit) 字，请先裁剪截图后再试。"
        }
    }
}

actor VisionOCRService {
    private let maximumCharacterCountOverride: Int?

    init(maximumCharacterCount: Int? = nil) {
        self.maximumCharacterCountOverride = maximumCharacterCount
    }

    func recognizeText(in image: CGImage) async throws -> String {
        try Task.checkCancellation()

        let cancelBox = CancellableVisionRequestBox()
        let lines: [RecognizedLine] = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    if cancelBox.isCancelled {
                        continuation.resume(throwing: CancellationError())
                        return
                    }

                    let request = VNRecognizeTextRequest()
                    request.recognitionLevel = .accurate
                    request.recognitionLanguages = ["zh-Hans", "en-US"]
                    request.usesLanguageCorrection = true

                    guard cancelBox.bind(request) else {
                        continuation.resume(throwing: CancellationError())
                        return
                    }

                    do {
                        let handler = VNImageRequestHandler(cgImage: image, orientation: .up, options: [:])
                        try handler.perform([request])
                        if cancelBox.isCancelled {
                            continuation.resume(throwing: CancellationError())
                            return
                        }

                        let extracted = (request.results ?? []).compactMap { observation -> RecognizedLine? in
                            guard let candidate = observation.topCandidates(1).first?.string else {
                                return nil
                            }
                            return RecognizedLine(boundingBox: observation.boundingBox, text: candidate)
                        }
                        continuation.resume(returning: extracted)
                    } catch {
                        if cancelBox.isCancelled {
                            continuation.resume(throwing: CancellationError())
                        } else {
                            continuation.resume(throwing: error)
                        }
                    }
                }
            }
        } onCancel: {
            cancelBox.cancel()
        }

        try Task.checkCancellation()

        let sortedLines = lines.sorted { left, right in
            let verticalDifference = abs(left.boundingBox.maxY - right.boundingBox.maxY)
            if verticalDifference > 0.015 {
                return left.boundingBox.maxY > right.boundingBox.maxY
            }
            return left.boundingBox.minX < right.boundingBox.minX
        }

        let text = sortedLines
            .map(\.text)
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let limit = maximumCharacterCountOverride ?? ModelResourceLoader.maximumOcrCharacters
        guard !text.isEmpty else { throw OCRError.noReadableText }
        guard text.count <= limit else { throw OCRError.textTooLong(limit) }
        return text
    }
}

private struct RecognizedLine: Sendable {
    let boundingBox: CGRect
    let text: String
}

private final class CancellableVisionRequestBox: @unchecked Sendable {
    private let lock = NSLock()
    private var request: VNRecognizeTextRequest?
    private var cancelled = false

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }

    func bind(_ newRequest: VNRecognizeTextRequest) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if cancelled {
            newRequest.cancel()
            return false
        }
        request = newRequest
        return true
    }

    func cancel() {
        lock.lock()
        cancelled = true
        let activeRequest = request
        lock.unlock()
        activeRequest?.cancel()
    }
}
