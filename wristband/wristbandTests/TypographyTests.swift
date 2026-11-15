//
//  TypographyTests.swift
//  wristbandTests
//
//  Swift Testing suite for F0-02 typography-fonts acceptance criteria.
//  Spec: .pipeline/f0-typography-fonts/spec.md
//
//  AC-2: Every PostScript name resolves to a non-nil UIFont (font bundled + UIAppFonts set).
//  AC-3: Both family names are enumerable via UIFont.familyNames.
//  AC-4: actual .wbType(.body) rendering grows from .large to .accessibility5.
//  Smoke: WBType.allCases.count == 10.
//

import Testing
import UIKit
import SwiftUI
@testable import wristband

// MARK: - Suite

@MainActor
@Suite("Typography tokens")
struct TypographyTests {

    // MARK: - AC-2: PostScript name registration

    @Test("each bundled font PostScript name loads as a UIFont",
          arguments: [
              "PlusJakartaSans-Medium",
              "PlusJakartaSans-SemiBold",
              "PlusJakartaSans-Bold",
              "PlusJakartaSans-ExtraBold",
              "BagelFatOne-Regular",
          ])
    func postScriptNameLoads(name: String) {
        #expect(UIFont(name: name, size: 16) != nil,
                "UIFont(name: \"\(name)\") returned nil — font missing from bundle or UIAppFonts")
    }

    // MARK: - AC-3: Family name enumeration

    @Test("Plus Jakarta Sans and Bagel Fat One are enumerable family names")
    func familyNamesVisible() {
        let families = UIFont.familyNames
        #expect(families.contains("Plus Jakarta Sans"),
                "\"Plus Jakarta Sans\" not found in UIFont.familyNames")
        #expect(families.contains("Bagel Fat One"),
                "\"Bagel Fat One\" not found in UIFont.familyNames")
    }

    // MARK: - AC-4: Dynamic Type wiring

    @Test("wbType body renders taller at AX5 without limiting its height")
    func bodyScalesUp() throws {
        func renderedSize(at size: DynamicTypeSize) throws -> CGSize {
            let renderer = ImageRenderer(content:
                Text("Every show deserves a wristband.")
                    .wbType(.body)
                    .environment(\.dynamicTypeSize, size)
                    .fixedSize(horizontal: false, vertical: true)
            )
            renderer.proposedSize = ProposedViewSize(width: 320, height: nil)
            let image = try #require(renderer.uiImage, "SwiftUI body specimen did not render")
            return image.size
        }

        let standard = try renderedSize(at: .large)
        let ax5 = try renderedSize(at: .accessibility5)
        #expect(standard.height > 0)
        #expect(ax5.height > standard.height,
                "Actual wbType body did not grow (standard: \(standard), AX5: \(ax5))")
        #expect(ax5.width <= 320, "AX5 body exceeded the proposed row width")
    }

    // MARK: - Smoke: case count

    @Test("WBType has exactly 10 cases")
    func caseCount() {
        #expect(WBType.allCases.count == 10)
    }
}
