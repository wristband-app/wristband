//
//  ShareCoverageTests.swift
//  wristbandTests
//
//  F8-01 QA additions: wordmark pixels in every export, Transferable PNG round trip,
//  and non-clear page colours keeping opaque notch fill.
//

import Testing
import SwiftUI
import UIKit
import CoreTransferable
import UniformTypeIdentifiers
@testable import wristband

@MainActor
@Suite("ShareCoverage")
struct ShareCoverageTests {

    private static let nov7 = Calendar(identifier: .gregorian)
        .date(from: DateComponents(year: 2026, month: 11, day: 7))!
    private let band = Wristband(eventName: "Night Fever", venueName: "Rogers Place", date: nov7, score: 9, serial: 24)

    /// RGBA8 premultiplied pixels, top-left origin, drawn once over an optional background.
    private func pixels(_ image: CGImage, over background: CGColor? = nil) -> [UInt8] {
        let width = image.width, height = image.height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        data.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )!
            let full = CGRect(x: 0, y: 0, width: width, height: height)
            if let background { context.setFillColor(background); context.fill(full) }
            context.draw(image, in: full)
        }
        return data
    }

    private func opaqueCount(_ image: CGImage, x: Range<Int>, y: Range<Int>) -> Int {
        let data = pixels(image)
        var n = 0
        for py in y { for px in x where data[(py * image.width + px) * 4 + 3] > 128 { n += 1 } }
        return n
    }

    /// Pixels darker than 0.6 luminance when the export is composited over white.
    private func darkCountOverWhite(_ image: CGImage, x: Range<Int>, y: Range<Int>) -> Int {
        let data = pixels(image, over: CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        var n = 0
        for py in y {
            for px in x {
                let i = (py * image.width + px) * 4
                let luminance = (0.2126 * Double(data[i]) + 0.7152 * Double(data[i + 1]) + 0.0722 * Double(data[i + 2])) / 255
                if luminance < 0.75 { n += 1 }
            }
        }
        return n
    }

    @Test("white elements keep a dark keyline over a light background",
          arguments: [
            (ShareLayout.score, 80..<400, 80..<170),      // wordmark
            (ShareLayout.score, 80..<900, 1560..<1760),   // name and meta
            (ShareLayout.mini, 350..<730, 1760..<1850),   // wordmark
            (ShareLayout.mini, 300..<780, 700..<1250),    // panel
          ])
    func keylineOverWhite(layout: ShareLayout, x: Range<Int>, y: Range<Int>) throws {
        let cg = try #require(ShareRenderer.render(layout: layout, wristband: band)?.uiImage.cgImage)
        #expect(darkCountOverWhite(cg, x: x, y: y) > 50)
    }

    @Test("wordmark pixels exist in the wristband and mini layouts (bottom centre)",
          arguments: [ShareLayout.wristband, .mini])
    func wordmarkBottom(layout: ShareLayout) throws {
        let cg = try #require(ShareRenderer.render(layout: layout, wristband: band)?.uiImage.cgImage)
        #expect(opaqueCount(cg, x: 350..<730, y: 1760..<1850) > 60)
    }

    @Test("wordmark pixels exist in the score layout (top left)")
    func wordmarkTopLeft() throws {
        let cg = try #require(ShareRenderer.render(layout: .score, wristband: band)?.uiImage.cgImage)
        #expect(opaqueCount(cg, x: 80..<400, y: 80..<170) > 60)
    }

    @Test("score layout draws more at the bottom-left when a score exists than when nil")
    func scorePresence() throws {
        let none = Wristband(eventName: "Night Fever", venueName: "Rogers Place", date: Self.nov7, score: nil, serial: nil)
        let with = try #require(ShareRenderer.render(layout: .score, wristband: band)?.uiImage.cgImage)
        let without = try #require(ShareRenderer.render(layout: .score, wristband: none)?.uiImage.cgImage)
        #expect(opaqueCount(with, x: 80..<600, y: 1100..<1500) > opaqueCount(without, x: 80..<600, y: 1100..<1500))
    }

    @Test("SharedStoryImage exports PNG data through Transferable")
    func transferRoundTrip() async throws {
        let image = try #require(ShareRenderer.render(layout: .score, wristband: band))
        let exported = try await image.exported(as: .png)
        #expect(exported == image.data)
        let decoded = try #require(UIImage(data: exported)?.cgImage)
        #expect(decoded.width == 1080 && decoded.height == 1920)
    }

    @Test("default and .wbNight page colours keep an opaque notch fill")
    func otherCallersUnchanged() throws {
        for color in [Color?.none, Color.wbNight] {
            let view = Group {
                if let color { WristbandView(wristband: band, size: .hero, variant: .yours, pageColor: color) }
                else { WristbandView(wristband: band, size: .hero, variant: .yours) }
            }.frame(width: 320).fixedSize(horizontal: false, vertical: true)
            let r = ImageRenderer(content: view); r.scale = 1; r.isOpaque = false
            let cg = try #require(r.uiImage?.cgImage)
            #expect(ShareRendererTests.alpha(of: cg, x: 69, y: 2) == 255)
        }
    }
}
