import SwiftUI
import UIKit

enum TraceMode: String, Identifiable {
    case camera, ar, lightbox
    var id: String { rawValue }
}

enum TraceFilter: String, CaseIterable, Identifiable {
    case original, grayscale, highContrast, outline, invert
    var id: String { rawValue }

    var label: String {
        switch self {
        case .original: return "Photo"
        case .grayscale: return "Gray"
        case .highContrast: return "Contrast"
        case .outline: return "Lines"
        case .invert: return "Invert"
        }
    }
}

/// Shared state for the image being traced and how it is displayed.
@MainActor
final class TraceSession: ObservableObject {
    // Image pipeline
    @Published private(set) var preparedImage: UIImage?
    @Published private(set) var displayImage: UIImage?
    @Published private(set) var isProcessing = false
    @Published var filter: TraceFilter = .original { didSet { reprocess() } }
    @Published var outlineDetail: Double = 0.5 { didSet { if filter == .outline { reprocess() } } }

    // Display
    @Published var opacity: Double = 0.5
    @Published var flipHorizontal = false
    @Published var showGrid = false
    @Published var gridDivisions = 4
    @Published var isLocked = false

    // 2D transform (camera + lightbox modes)
    @Published var offset: CGSize = .zero
    @Published var scale: CGFloat = 1
    @Published var rotation: Angle = .zero

    /// Incremented to ask the AR view to remove its placed image.
    @Published private(set) var arResetToken = 0

    private var processingTask: Task<Void, Never>?

    func setImage(_ image: UIImage) {
        isProcessing = true
        Task {
            let prepared = await Task.detached(priority: .userInitiated) {
                ImageProcessor.prepare(image)
            }.value
            self.preparedImage = prepared
            self.resetTransform()
            self.reprocess(debounce: false)
        }
    }

    func resetTransform() {
        offset = .zero
        scale = 1
        rotation = .zero
    }

    func resetARPlacement() {
        arResetToken += 1
    }

    private func reprocess(debounce: Bool = true) {
        processingTask?.cancel()
        guard let source = preparedImage else { return }
        let filter = self.filter
        let detail = self.outlineDetail
        isProcessing = true
        processingTask = Task {
            if debounce {
                try? await Task.sleep(nanoseconds: 120_000_000)
            }
            guard !Task.isCancelled else { return }
            let result = await Task.detached(priority: .userInitiated) {
                ImageProcessor.apply(filter, to: source, detail: detail)
            }.value
            guard !Task.isCancelled else { return }
            self.displayImage = result
            self.isProcessing = false
        }
    }
}
