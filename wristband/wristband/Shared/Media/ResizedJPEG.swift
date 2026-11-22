//
//  ResizedJPEG.swift
//  wristband
//
//  Shared ImageIO resize for avatars (512 px square) and wristband photos (1600 px long side).
//  The thumbnail bakes orientation in and no source properties are copied, so EXIF, GPS and
//  TIFF never reach the output. ImageIO thumbnailing keeps memory bounded for 48 MP originals.
//

import Foundation
import ImageIO
import UniformTypeIdentifiers

nonisolated enum ResizedJPEG {

    enum Failure: Error { case unreadable, tooLarge }

    /// Wristband photo settings: 1600 px long side, quality 0.8 then 0.6, at most 1.5 MB.
    static func photo(from data: Data) throws -> Data {
        try make(from: data, maxPixel: 1600, squareCrop: false, maxBytes: 1_500_000, qualities: [0.8, 0.6])
    }

    /// Never upscales. With `squareCrop` the short side ends at `maxPixel`; otherwise the long side does.
    /// Tries each quality in order and throws `.tooLarge` if none fits `maxBytes`.
    static func make(from data: Data, maxPixel: Int, squareCrop: Bool, maxBytes: Int, qualities: [Double] = [0.8]) throws -> Data {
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
        let target = squareCrop ? Int((Double(maxPixel) * longSide / shortSide).rounded(.up)) : maxPixel

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: min(Int(longSide), target), // never upscales
        ]
        guard var image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw Failure.unreadable
        }

        if squareCrop {
            let side = min(image.width, image.height, maxPixel)
            let cropRect = CGRect(x: (image.width - side) / 2, y: (image.height - side) / 2, width: side, height: side)
            guard let square = image.cropping(to: cropRect) else { throw Failure.unreadable }
            image = square
        }

        for quality in qualities {
            let output = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else {
                throw Failure.unreadable
            }
            // No source properties are copied, so EXIF, GPS and TIFF never reach the file.
            CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
            guard CGImageDestinationFinalize(destination) else { throw Failure.unreadable }
            if output.length <= maxBytes { return output as Data }
        }
        throw Failure.tooLarge
    }
}
