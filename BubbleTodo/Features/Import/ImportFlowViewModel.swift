import Combine
import Foundation
import PhotosUI
import SwiftUI
import UIKit

@MainActor
final class ImportFlowViewModel: ObservableObject {
    enum Stage: Equatable {
        case empty
        case loadingImage
        case preview
        case readingText
        case extracting
        case review
        case failed
    }

    @Published private(set) var stage: Stage = .empty
    @Published private(set) var previewImage: UIImage?
    @Published private(set) var drafts: [TodoDraft] = []
    @Published private(set) var usedFallback = false
    @Published private(set) var errorMessage = ""
    @Published private(set) var imageFingerprint: String?
    @Published var isConversationDateConfirmed = false
    @Published var conversationDate = Date.now

    @Published var capturedAt = Date.now
    @Published var isGroup = false
    @Published private(set) var q8Result: Q8Result?
    private let engine = Q8Engine.shared
    private var processingTask: Task<Void, Never>?

    func load(photo item: PhotosPickerItem?) {
        guard let item else { return }
        processingTask?.cancel()
        stage = .loadingImage
        errorMessage = ""

        processingTask = Task {
            do {
                guard let data = try await item.loadTransferable(type: Data.self),
                      !data.isEmpty else {
                    throw ImportFlowError.imageUnavailable
                }
                try Task.checkCancellation()
                guard let image = UIImage(data: data) else {
                    throw ImportFlowError.imageUnavailable
                }

                applyLoadedImage(image, data: data)
            } catch is CancellationError {
                return
            } catch {
                if !Task.isCancelled { fail(error) }
            }
        }
    }

    func load(imageData data: Data) {
        processingTask?.cancel()
        processingTask = nil
        stage = .loadingImage
        errorMessage = ""

        guard let image = UIImage(data: data) else {
            fail(ImportFlowError.imageUnavailable)
            return
        }

        applyLoadedImage(image, data: data)
    }

    func startRecognition() {
        guard let previewImage, let cgImage = previewImage.normalizedCGImage else {
            fail(ImportFlowError.imageUnavailable)
            return
        }

        processingTask?.cancel()
        stage = .readingText
        errorMessage = ""
        let clock = Q8Clock(anchor: isConversationDateConfirmed ? conversationDate : nil,
                            captured: capturedAt, imported: .now, zone: .current)
        let group = isGroup
        processingTask = Task {
            do {
#if DEBUG
                // Only the old UI test fixture gets a simulated pipeline.
                if ShortcutAutoSaveDemo.isEnabled {
                    let text = try await VisionOCRService().recognizeText(in: cgImage)
                    stage = .extracting
                    try await Task.sleep(nanoseconds: 1_800_000_000)
                    let demo = try await TodoExtractionService().extract(ocrText: text)
                    try Task.checkCancellation()
                    drafts = demo.drafts
                    usedFallback = demo.usedFallback
                    stage = .review
                    return
                }
#endif
                let frame = try await engine.prepare(image: cgImage)
                try Task.checkCancellation()
                stage = .extracting
                let result = try await engine.extract(frame: frame, clock: clock, group: group)
                try Task.checkCancellation()
                q8Result = result
                drafts = result.drafts
                usedFallback = false
                stage = .review
            } catch is CancellationError {
                return
            } catch {
                if !Task.isCancelled { fail(error) }
            }
        }
    }

    func cancelProcessing() {
        processingTask?.cancel()
        processingTask = nil
        stage = previewImage == nil ? .empty : .preview
    }

    func retry() {
        errorMessage = ""
        stage = previewImage == nil ? .empty : .preview
    }

    func clearSession() {
        processingTask?.cancel()
        processingTask = nil
        imageFingerprint = nil
        previewImage = nil
        q8Result = nil
        drafts = []
        usedFallback = false
        errorMessage = ""
        isConversationDateConfirmed = false
        conversationDate = .now
        stage = .empty
    }

    private func applyLoadedImage(_ image: UIImage, data: Data) {
        imageFingerprint = ScreenshotFingerprint.make(data)
        previewImage = image
        q8Result = nil
        drafts = []
        usedFallback = false
        isConversationDateConfirmed = false
        capturedAt = Q8Clock.photoTime(in: data) ?? .now
        conversationDate = capturedAt
        isGroup = false
        stage = .preview
    }

    private func fail(_ error: Error) {
        errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        stage = .failed
    }
}

private enum ImportFlowError: LocalizedError {
    case imageUnavailable

    var errorDescription: String? {
        "这张图片无法读取，请换一张后再试。"
    }
}

private extension UIImage {
    var normalizedCGImage: CGImage? {
        if imageOrientation == .up, let cgImage {
            return cgImage
        }

        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: size))
        }.cgImage
    }
}
