//
//  ShareRendererTests.swift
//  wristbandTests
//
//  F8-01: every layout exports exactly 1080×1920 with alpha and transparent corners;
//  WristbandView with a clear page colour punches real notch holes.
//

import Testing
import SwiftUI
import UIKit
@testable import wristband

@MainActor
@Suite("ShareRenderer")
struct ShareRendererTests {

    private static let nov7 = Calendar(identifier: .gregorian)
        .date(from: DateComponents(year: 2026, month: 11, day: 7))!
    private let band = Wristband(eventName: "Night Fever", venueName: "Rogers Place", date: nov7, score: 9, serial: 24)
    private let longBand = Wristband(
        eventName: "An Incredibly Long Event Name That Wraps Onto Several Lines",
        venueName: "The Incredible Very Long Venue Name Hall", date: nov7, score: 10, serial: nil)

    /// Alpha (0...255) of one pixel, top-left origin.
    static func alpha(of image: CGImage, x: Int, y: Int) -> UInt8 {
        var pixel = [UInt8](repeating: 0, count: 4)
        pixel.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )!
            context.draw(image, in: CGRect(x: -x, y: -(image.height - 1 - y), width: image.width, height: image.height))
        }
        return pixel[3]
    }

    private let bands = (0..<5).map { WristbandTower.Band(id: UUID(), style: BandStyle(seed: "\($0)")) }

    @Test("a sticker renders at exactly 1080×1920 on a transparent page", arguments: ShareLayout.allCases)
    func stickerSize(layout: ShareLayout) throws {
        let content = ShareContent(layout: layout, wristband: band, bands: bands, isSticker: true)
        let image = try #require(ShareRenderer.render(content))
        let decoded = try #require(UIImage(data: image.data)?.cgImage)
        #expect(decoded.width == 1080 && decoded.height == 1920)
        #expect(Self.alpha(of: decoded, x: 2, y: 2) == 0)
        // The sticker itself is there: something solid between the middle and the wordmark.
        #expect((1100..<1700).contains { Self.alpha(of: decoded, x: 540, y: $0) == 255 })
    }

    @Test("a story fills the page with a photo or the show's colour", arguments: [true, false])
    func storyIsOpaque(hasPhoto: Bool) throws {
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 20)).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 40, height: 20))
        }
        let content = ShareContent(wristband: band, photo: hasPhoto ? photo : nil)
        let image = try #require(ShareRenderer.render(content)?.uiImage.cgImage)
        for point in [(2, 2), (1077, 2), (2, 1917), (1077, 1917)] {
            #expect(Self.alpha(of: image, x: point.0, y: point.1) == 255)
        }
    }

    @Test("long names and a missing score still render at the same size", arguments: ShareLayout.allCases)
    func longAndNoScore(layout: ShareLayout) throws {
        let noScore = Wristband(eventName: "Night Fever", venueName: "Rogers Place", date: Self.nov7, score: nil, serial: nil)
        for subject in [longBand, noScore] {
            let content = ShareContent(layout: layout, wristband: subject, bands: bands)
            let cgImage = try #require(ShareRenderer.render(content)?.uiImage.cgImage)
            #expect(cgImage.width == 1080 && cgImage.height == 1920)
        }
    }

    // MARK: - WristbandView transparency

    @Test("a band exports with see-through corners and a solid body")
    func bandCorners() throws {
        let view = WristbandView(wristband: band, size: .hero, variant: .yours)
            .frame(width: 320)
            .fixedSize(horizontal: false, vertical: true)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        renderer.isOpaque = false
        let image = try #require(renderer.uiImage?.cgImage)
        #expect(Self.alpha(of: image, x: 1, y: 1) == 0)
        #expect(Self.alpha(of: image, x: 160, y: 40) == 255)
    }
}
