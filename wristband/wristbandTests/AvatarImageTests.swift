//
//  AvatarImageTests.swift
//  wristbandTests
//
//  F9-02b: downscale, square crop, JPEG, no metadata.
//

import Testing
import Foundation
import ImageIO
import UniformTypeIdentifiers
@testable import wristband

@Suite("AvatarImage")
struct AvatarImageTests {

    /// A JPEG of the given size with optional EXIF orientation and a GPS dictionary.
    private func makeJPEG(width: Int, height: Int, orientation: Int = 1, withGPS: Bool = false) throws -> Data {
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(red: 0.9, green: 0.3, blue: 0.1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try #require(context.makeImage())
        let output = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil))
        var properties: [CFString: Any] = [kCGImagePropertyOrientation: orientation]
        if withGPS {
            properties[kCGImagePropertyGPSDictionary] = [kCGImagePropertyGPSLatitude: 51.5, kCGImagePropertyGPSLongitude: -0.12]
            properties[kCGImagePropertyExifDictionary] = [kCGImagePropertyExifUserComment: "secret"]
        }
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        return output as Data
    }

    private func properties(of data: Data) throws -> [CFString: Any] {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        return try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    }

    @Test("4000x3000 with GPS and EXIF becomes a 512 square JPEG without metadata")
    func downscalesAndStrips() throws {
        let output = try AvatarImage.jpeg(from: try makeJPEG(width: 4000, height: 3000, withGPS: true))
        let source = try #require(CGImageSourceCreateWithData(output as CFData, nil))
        #expect(CGImageSourceGetType(source) as String? == "public.jpeg")
        let result = try properties(of: output)
        #expect(result[kCGImagePropertyPixelWidth] as? Int == 512)
        #expect(result[kCGImagePropertyPixelHeight] as? Int == 512)
        #expect(result[kCGImagePropertyGPSDictionary] == nil)
        let exif = result[kCGImagePropertyExifDictionary] as? [CFString: Any]
        #expect(exif?[kCGImagePropertyExifUserComment] == nil)
        #expect(output.count <= AvatarImage.maxBytes)
    }

    @Test("orientation 6 on 400x200 swaps the axes and crops to 200x200")
    func rotated() throws {
        let result = try properties(of: AvatarImage.jpeg(from: makeJPEG(width: 400, height: 200, orientation: 6)))
        #expect(result[kCGImagePropertyPixelWidth] as? Int == 200)
        #expect(result[kCGImagePropertyPixelHeight] as? Int == 200)
    }

    @Test("small images are cropped but never upscaled")
    func noUpscale() throws {
        let result = try properties(of: AvatarImage.jpeg(from: makeJPEG(width: 100, height: 50)))
        #expect(result[kCGImagePropertyPixelWidth] as? Int == 50)
        #expect(result[kCGImagePropertyPixelHeight] as? Int == 50)
    }

    @Test("garbage bytes throw")
    func garbage() {
        #expect(throws: AvatarImage.Failure.self) { try AvatarImage.jpeg(from: Data([1, 2, 3, 4])) }
    }
}
