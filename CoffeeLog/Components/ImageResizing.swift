import ImageIO
import SwiftUI
import UIKit

extension UIImage {
    /// Redraws the image upright (applying EXIF orientation) with its longest side at most `maxSide` pixels.
    nonisolated func resized(maxSide: CGFloat) -> UIImage {
        let pixelSize = CGSize(width: size.width * scale, height: size.height * scale)
        let factor = min(1, maxSide / max(pixelSize.width, pixelSize.height))
        let target = CGSize(width: pixelSize.width * factor, height: pixelSize.height * factor)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }
}

/// Decode only enough pixels for the visible photo, once per image rather than on each keystroke.
struct BagPhoto: View {
    let data: Data
    let maxPixels: Int
    var fill = false
    @State private var thumbnail: UIImage?

    var body: some View {
        Group {
            if let thumbnail {
                Image(uiImage: thumbnail).resizable()
                    .aspectRatio(contentMode: fill ? .fill : .fit)
            } else {
                Color.clear.frame(height: fill ? 72 : 260)
            }
        }
        .task(id: data) {
            let image = await Self.decode(data, maxPixels: maxPixels)
            guard !Task.isCancelled else { return }
            thumbnail = image
        }
    }

    @concurrent private static func decode(_ data: Data, maxPixels: Int) async -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }

    @concurrent static func prepare(_ image: UIImage) async -> (scan: UIImage, jpeg: Data?) {
        let scan = image.resized(maxSide: 2400)
        return (scan, scan.resized(maxSide: 1200).jpegData(compressionQuality: 0.8))
    }
}
