import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

/// Core Image helpers. All functions are thread-safe and meant to run off the main thread.
enum ImageProcessor {
    private static let context = CIContext(options: [.cacheIntermediates: false])

    /// Bakes in EXIF orientation and downsizes very large photos so filters stay fast.
    static func prepare(_ image: UIImage, maxDimension: CGFloat = 2048) -> UIImage {
        let pixelWidth = image.size.width * image.scale
        let pixelHeight = image.size.height * image.scale
        let longest = max(pixelWidth, pixelHeight)
        guard longest > 0 else { return image }
        let factor = min(1, maxDimension / longest)
        let target = CGSize(width: (pixelWidth * factor).rounded(),
                            height: (pixelHeight * factor).rounded())

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }

    static func apply(_ filter: TraceFilter, to image: UIImage, detail: Double) -> UIImage {
        guard filter != .original, let cgImage = image.cgImage else { return image }
        let input = CIImage(cgImage: cgImage)
        let output: CIImage?

        switch filter {
        case .original:
            output = input

        case .grayscale:
            let f = CIFilter.colorControls()
            f.inputImage = input
            f.saturation = 0
            output = f.outputImage

        case .highContrast:
            let f = CIFilter.colorControls()
            f.inputImage = input
            f.saturation = 0
            f.contrast = 1.9
            f.brightness = 0.05
            output = f.outputImage

        case .invert:
            let f = CIFilter.colorInvert()
            f.inputImage = input
            output = f.outputImage

        case .outline:
            // Black line art on a transparent background: ideal over a camera feed.
            let d = Float(min(max(detail, 0), 1))
            let f = CIFilter.lineOverlay()
            f.inputImage = input
            f.nrNoiseLevel = 0.07 - 0.05 * d
            f.nrSharpness = 0.71
            f.edgeIntensity = 0.6 + 2.4 * d
            f.threshold = 0.25 - 0.21 * d
            f.contrast = 50
            output = f.outputImage
        }

        guard let result = output?.cropped(to: input.extent),
              let rendered = context.createCGImage(result, from: input.extent) else {
            return image
        }
        return UIImage(cgImage: rendered)
    }

    /// Draws a grid on top of the image (used for the AR texture, where SwiftUI overlays can't go).
    static func addingGrid(to image: UIImage, divisions: Int) -> UIImage {
        let size = image.size
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            image.draw(at: .zero)
            let cg = ctx.cgContext
            cg.setStrokeColor(UIColor.systemRed.withAlphaComponent(0.8).cgColor)
            cg.setLineWidth(max(1, min(size.width, size.height) / 400))
            let n = max(divisions, 1)
            for i in 1..<n {
                let x = size.width * CGFloat(i) / CGFloat(n)
                let y = size.height * CGFloat(i) / CGFloat(n)
                cg.move(to: CGPoint(x: x, y: 0)); cg.addLine(to: CGPoint(x: x, y: size.height))
                cg.move(to: CGPoint(x: 0, y: y)); cg.addLine(to: CGPoint(x: size.width, y: y))
            }
            cg.strokePath()
            cg.stroke(CGRect(origin: .zero, size: size))
        }
    }
}
