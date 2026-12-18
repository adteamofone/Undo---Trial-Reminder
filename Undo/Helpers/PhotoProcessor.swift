import Foundation
import ImageIO
import UIKit
import UniformTypeIdentifiers

/// Downsamples an image to a maximum pixel dimension and re-encodes it
/// as JPEG, using ImageIO thumbnails so the full-size image is never
/// decoded into memory just to be shrunk (Duezy-style thrift, adapted
/// for receipt/item photos).
enum ImageDownsampler {

    /// Returns JPEG data whose longest edge is at most `maxDimension`
    /// pixels, or nil if the source data isn't a decodable image.
    static func downsampledJPEG(from data: Data, maxDimension: CGFloat, quality: CGFloat = 0.8) -> Data? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else {
            return nil
        }
        // ThumbnailMaxPixelSize caps the longest edge; images already
        // smaller than the cap keep their original size (no upscale).
        let thumbnailOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxDimension,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions as CFDictionary) else {
            return nil
        }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            output, UTType.jpeg.identifier as CFString, 1, nil
        ) else {
            return nil
        }
        let encodeOptions = [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary
        CGImageDestinationAddImage(destination, image, encodeOptions)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }
}

/// Prepares a picked photo for storage in `DeadlineItem.photoData`:
/// JPEG-compressed with the longest edge capped at 1600px (spec).
enum PhotoProcessor {

    /// Longest-edge cap for stored photos, in pixels.
    static let maxDimension: CGFloat = 1600

    /// Compresses raw picked-photo data for storage. Falls back to a
    /// UIKit scale-and-encode if ImageIO can't thumbnail the source;
    /// returns nil only when the data isn't an image at all.
    static func process(photoData data: Data) -> Data? {
        if let downsampled = ImageDownsampler.downsampledJPEG(from: data, maxDimension: maxDimension) {
            return downsampled
        }
        guard let image = UIImage(data: data) else { return nil }
        let longestEdge = max(image.size.width, image.size.height)
        guard longestEdge > 0 else { return nil }
        let scale = min(1, maxDimension / longestEdge)
        let targetSize = CGSize(
            width: (image.size.width * scale).rounded(),
            height: (image.size.height * scale).rounded()
        )
        let renderer = UIGraphicsImageRenderer(size: targetSize)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
        return resized.jpegData(compressionQuality: 0.8)
    }
}
