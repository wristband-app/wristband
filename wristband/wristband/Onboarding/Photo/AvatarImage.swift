//
//  AvatarImage.swift
//  wristband
//
//  F9-02b: turns a picked photo into a 512 px square JPEG (quality 0.8) with no metadata.
//  ImageIO thumbnailing keeps memory bounded for 48 MP originals.
//

import Foundation
import ImageIO
import UniformTypeIdentifiers

nonisolated enum AvatarImage {

    enum Failure: Error { case unreadable, tooLarge }

    static let maxPixel = 512
    static let maxBytes = 1_000_000

    static func jpeg(from data: Data) throws -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0
        else { throw Failure.unreadable }

        // Orientation 5-8 swaps the axes; the thumbnail below bakes the rotation in.
        let orientation = properties[kCGImagePropertyOrientation] as? Int ?? 1
        let (displayWidth, displayHeight) = (5...8).contains(orientation) ? (height, width) : (width, height)
        let longSide = Double(max(displayWidth, displayHeight))
        let shortSide = Double(min(displayWidth, displayHeight))

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: min(Int(longSide), Int((Double(maxPixel) * longSide / shortSide).rounded(.up))), // never upscales
        ]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw Failure.unreadable
        }

        let side = min(thumbnail.width, thumbnail.height, maxPixel)
        let cropRect = CGRect(x: (thumbnail.width - side) / 2, y: (thumbnail.height - side) / 2, width: side, height: side)
        guard let square = thumbnail.cropping(to: cropRect) else { throw Failure.unreadable }

        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw Failure.unreadable
        }
        // No source properties are copied, so EXIF, GPS and TIFF never reach the file.
        CGImageDestinationAddImage(destination, square, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw Failure.unreadable }
        guard output.length <= maxBytes else { throw Failure.tooLarge }
        return output as Data
    }
}
