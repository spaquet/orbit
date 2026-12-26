import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO
import UIKit
import Vision

/// On-device photo work. Nothing here writes files or uses the network.
nonisolated enum PhotoProcessor {
    private static let context = CIContext()

    /// Decodes a bounded, upright copy of an imported photo.
    @concurrent
    static func load(_ data: Data) async -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1_600,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: image)
    }

    /// Applies the system's automatic color and light corrections.
    @concurrent
    static func enhance(_ image: UIImage) async -> UIImage? {
        guard let cgImage = image.cgImage else { return nil }
        let input = CIImage(cgImage: cgImage)
        let output = input.autoAdjustmentFilters(options: [.redEye: false]).reduce(input) { image, filter in
            filter.setValue(image, forKey: kCIInputImageKey)
            return filter.outputImage ?? image
        }
        return render(output, in: input.extent)
    }

    /// Places the person in front of a soft gradient.
    @concurrent
    static func replaceBackground(_ image: UIImage) async -> UIImage? {
        guard let cgImage = image.cgImage else { return nil }
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage)
        guard (try? handler.perform([request])) != nil, let result = request.results?.first,
              let mask = try? result.generateScaledMaskForImage(forInstances: result.allInstances, from: handler) else { return nil }
        let input = CIImage(cgImage: cgImage)
        let gradient = CIFilter.linearGradient()
        gradient.point0 = CGPoint(x: 0, y: input.extent.height)
        gradient.point1 = CGPoint(x: input.extent.width, y: 0)
        gradient.color0 = CIColor(red: 0.45, green: 0.62, blue: 1)
        gradient.color1 = CIColor(red: 1, green: 0.72, blue: 0.62)
        let blend = CIFilter.blendWithMask()
        blend.inputImage = input
        blend.backgroundImage = gradient.outputImage?.cropped(to: input.extent)
        blend.maskImage = CIImage(cvPixelBuffer: mask)
        return blend.outputImage.flatMap { render($0, in: input.extent) }
    }

    /// Draws fresh pixels and encodes the shared thumbnail format.
    ///
    /// `crop` is the visible square in image points.
    ///
    /// - Returns: A baseline JPEG within the size limit, or `nil` when no quality makes it fit.
    static func standardize(_ image: UIImage, crop: CGRect) -> Data? {
        let side = CGFloat(StandardImage.side)
        let format = UIGraphicsImageRendererFormat()
        // !!!: Keep all three settings. The defaults follow the screen, including its scale and wide color, and would produce
        // different dimensions and colors from the shared format.
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let scale = side / crop.width
        let result = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: side, height: side))
            image.draw(in: CGRect(
                x: -crop.minX * scale, y: -crop.minY * scale,
                width: image.size.width * scale, height: image.size.height * scale))
        }
        for quality in stride(from: 0.8, through: 0.05, by: -0.075) {
            guard let encoded = result.jpegData(compressionQuality: quality) else { return nil }
            // !!!: Privacy. New pixels carry no metadata from the original, but the encoder adds its own. Don't skip this step.
            let data = StandardImage.strippingMetadata(encoded)
            if data.count <= StandardImage.maxBytes { return StandardImage.isBaseline(data) ? data : nil }
        }
        return nil
    }

    private static func render(_ image: CIImage, in extent: CGRect) -> UIImage? {
        context.createCGImage(image, from: extent).map { UIImage(cgImage: $0) }
    }
}
