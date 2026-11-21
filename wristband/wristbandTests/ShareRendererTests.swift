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

    @Test("every layout renders at exactly 1080×1920 with alpha and a transparent corner",
          arguments: ShareLayout.allCases)
    func exportSize(layout: ShareLayout) throws {
        let image = try #require(ShareRenderer.render(layout: layout, wristband: band))
        let cgImage = try #require(image.uiImage.cgImage)
        #expect(cgImage.width == 1080)
        #expect(cgImage.height == 1920)
        #expect(![.none, .noneSkipFirst, .noneSkipLast].contains(cgImage.alphaInfo))
        #expect(Self.alpha(of: cgImage, x: 2, y: 2) == 0)

        let decoded = try #require(UIImage(data: image.data)?.cgImage)
        #expect(decoded.width == 1080)
        #expect(decoded.height == 1920)
    }

    @Test("long names and a missing score still render at the same size",
          arguments: ShareLayout.allCases)
    func longAndNoScore(layout: ShareLayout) throws {
        let noScore = Wristband(eventName: "Night Fever", venueName: "Rogers Place", date: Self.nov7, score: nil, serial: nil)
        for subject in [longBand, noScore] {
            let cgImage = try #require(ShareRenderer.render(layout: layout, wristband: subject)?.uiImage.cgImage)
            #expect(cgImage.width == 1080 && cgImage.height == 1920)
        }
    }

    // MARK: - WristbandView notches

    private func renderHero(pageColor: Color?) throws -> CGImage {
        let view = Group {
            if let pageColor {
                WristbandView(wristband: band, size: .hero, variant: .yours, pageColor: pageColor)
            } else {
                WristbandView(wristband: band, size: .hero, variant: .yours)
            }
        }
        .frame(width: 320)
        .fixedSize(horizontal: false, vertical: true)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        renderer.isOpaque = false
        return try #require(renderer.uiImage?.cgImage)
    }

    @Test("pageColor .clear cuts a real hole at the top notch; paper stays opaque")
    func notchCutOut() throws {
        let clear = try renderHero(pageColor: .clear)
        #expect(Self.alpha(of: clear, x: 69, y: 2) == 0)
        // Away from the notch the band is still solid.
        #expect(Self.alpha(of: clear, x: 200, y: 48) == 255)

        let paper = try renderHero(pageColor: nil)
        #expect(Self.alpha(of: paper, x: 69, y: 2) == 255)
    }
}
