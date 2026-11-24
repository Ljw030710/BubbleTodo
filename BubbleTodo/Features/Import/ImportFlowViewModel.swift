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

    private let ocrService = VisionOCRService()
    private let extractionService = TodoExtractionService()
    private var imageData: Data?
    private var processingTask: Task<Void, Never>?

    func load(photo item: PhotosPickerItem?) {
        guard let item else { return }
        processingTask?.cancel()
        stage = .loadingImage
        errorMessage = ""

        processingTask = Task {
            do {
                guard let data = try await item.loadTransferable(type: Data.self),
                      !Task.isCancelled else {
                    throw ImportFlowError.imageUnavailable
                }
                guard let image = UIImage(data: data) else {
                    throw ImportFlowError.imageUnavailable
                }

                applyLoadedImage(image, data: data)
            } catch is CancellationError {
                stage = previewImage == nil ? .empty : .preview
            } catch {
                fail(error)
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
        let conversationAnchorDate = confirmedConversationAnchorDate

        processingTask = Task {
            do {
                let text = try await ocrService.recognizeText(in: cgImage)
                try Task.checkCancellation()
                stage = .extracting

#if DEBUG
                if ShortcutAutoSaveDemo.isEnabled {
                    try await Task.sleep(nanoseconds: 1_800_000_000)
                    try Task.checkCancellation()
                }
#endif

                let result = try await extractionService.extract(
                    ocrText: text,
                    conversationAnchorDate: conversationAnchorDate
                )
                try Task.checkCancellation()
                drafts = result.drafts
                usedFallback = result.usedFallback
                stage = .review
            } catch is CancellationError {
                stage = .preview
            } catch {
                fail(error)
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
        imageData = nil
        imageFingerprint = nil
        previewImage = nil
        drafts = []
        usedFallback = false
        errorMessage = ""
        isConversationDateConfirmed = false
        conversationDate = .now
        stage = .empty
    }

    private var confirmedConversationAnchorDate: Date? {
        guard isConversationDateConfirmed else { return nil }

        let calendar = Calendar.current
        return calendar.date(
            bySettingHour: 12,
            minute: 0,
            second: 0,
            of: conversationDate
        ) ?? conversationDate
    }

    private func applyLoadedImage(_ image: UIImage, data: Data) {
        imageData = data
        imageFingerprint = ScreenshotFingerprint.make(data)
        previewImage = image
        drafts = []
        usedFallback = false
        isConversationDateConfirmed = false
        conversationDate = .now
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
