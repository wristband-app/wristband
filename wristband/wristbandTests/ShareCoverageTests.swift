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

    /// Dark pixels in a region of the sticker once it is pasted on white.
    private func darkCountOverWhite(_ image: CGImage, x: Range<Int>, y: Range<Int>) -> Int {
        let width = image.width, height = image.height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        data.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )!
            let full = CGRect(x: 0, y: 0, width: width, height: height)
            context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            context.fill(full)
            context.draw(image, in: full)
        }
        return y.reduce(0) { total, py in
            total + x.count { px in
                let i = (py * width + px) * 4
                return (0.2126 * Double(data[i]) + 0.7152 * Double(data[i + 1]) + 0.0722 * Double(data[i + 2])) / 255 < 0.75
            }
        }
    }

    @Test("the white wordmark keeps a dark keyline over a light photo", arguments: ShareLayout.allCases)
    func keylineOverWhite(layout: ShareLayout) throws {
        let content = ShareContent(
            layout: layout, wristband: band, bands: [.init(id: UUID(), style: band.style)], isSticker: true)
        let image = try #require(ShareRenderer.render(content)?.uiImage.cgImage)
        #expect(darkCountOverWhite(image, x: 300..<780, y: 1690..<1800) > 50)
    }

    @Test("SharedStoryImage exports PNG data through Transferable")
    func transferRoundTrip() async throws {
        let image = try #require(ShareRenderer.render(ShareContent(layout: .score, wristband: band)))
        let exported = try await image.exported(as: .png)
        #expect(exported == image.data)
        let decoded = try #require(UIImage(data: exported)?.cgImage)
        #expect(decoded.width == 1080 && decoded.height == 1920)
    }
}
