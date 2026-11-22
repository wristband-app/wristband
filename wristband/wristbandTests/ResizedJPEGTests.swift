//
//  ResizedJPEGTests.swift
//  wristbandTests
//
//  DF-2b: the shared resize used for wristband photos (avatars are covered by AvatarImageTests).
//

import Testing
import Foundation
import ImageIO
import UniformTypeIdentifiers
@testable import wristband

@Suite("ResizedJPEG")
struct ResizedJPEGTests {

    private func makeJPEG(width: Int, height: Int, orientation: Int = 1) throws -> Data {
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(red: 0.2, green: 0.5, blue: 0.8, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let output = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try #require(context.makeImage()), [
            kCGImagePropertyOrientation: orientation,
            kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 51.5],
        ] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        return output as Data
    }

    private func properties(of data: Data) throws -> [CFString: Any] {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        return try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    }

    @Test("photo: long side 1600, aspect kept, JPEG with no GPS")
    func photoSizeAndFormat() throws {
        let output = try ResizedJPEG.photo(from: makeJPEG(width: 4000, height: 3000))
        let result = try properties(of: output)
        #expect(result[kCGImagePropertyPixelWidth] as? Int == 1600)
        #expect(result[kCGImagePropertyPixelHeight] as? Int == 1200)
        #expect(result[kCGImagePropertyGPSDictionary] == nil)
        #expect(output.prefix(3) == Data([0xFF, 0xD8, 0xFF]))
        #expect(output.count <= 1_500_000)
    }

    @Test("never upscales a small image")
    func noUpscale() throws {
        let result = try properties(of: ResizedJPEG.photo(from: makeJPEG(width: 300, height: 200)))
        #expect(result[kCGImagePropertyPixelWidth] as? Int == 300)
        #expect(result[kCGImagePropertyPixelHeight] as? Int == 200)
    }

    @Test("orientation 6 swaps the dimensions")
    func rotated() throws {
        let result = try properties(of: ResizedJPEG.photo(from: makeJPEG(width: 2400, height: 1200, orientation: 6)))
        #expect(result[kCGImagePropertyPixelWidth] as? Int == 800)
        #expect(result[kCGImagePropertyPixelHeight] as? Int == 1600)
    }

    @Test("squareCrop ends at maxPixel on the short side")
    func square() throws {
        let result = try properties(of: ResizedJPEG.make(from: makeJPEG(width: 2000, height: 1000), maxPixel: 256, squareCrop: true, maxBytes: 1_000_000))
        #expect(result[kCGImagePropertyPixelWidth] as? Int == 256)
        #expect(result[kCGImagePropertyPixelHeight] as? Int == 256)
    }

    @Test("too large throws, garbage is unreadable")
    func failures() throws {
        let source = try makeJPEG(width: 800, height: 600)
        #expect(throws: ResizedJPEG.Failure.tooLarge) {
            try ResizedJPEG.make(from: source, maxPixel: 800, squareCrop: false, maxBytes: 10, qualities: [0.8, 0.6])
        }
        #expect(throws: ResizedJPEG.Failure.unreadable) { try ResizedJPEG.photo(from: Data([1, 2, 3])) }
    }
}
