//
//  TypographyTests.swift
//  wristbandTests
//
//  Every font token resolves to a bundled font, and text grows with Dynamic Type.
//

import Testing
import UIKit
import SwiftUI
@testable import wristband

// MARK: - Suite

@MainActor
@Suite("Typography tokens")
struct TypographyTests {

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

    // MARK: - F0-04: allCases font loading

    /// Iterates every WBType case (including the ten added in F0-04) and confirms
    /// the PostScript name it references resolves to a non-nil UIFont.
    /// This catches any future token whose postScriptName is mis-typed or whose
    /// file is absent, without maintaining a separate list of names.
    @Test("every WBType case resolves to a loadable UIFont",
          arguments: WBType.allCases)
    func allCasesLoadFont(token: WBType) {
        #expect(
            UIFont(name: token.postScriptName, size: token.size) != nil,
            "\(token.swiftName): UIFont(name: \"\(token.postScriptName)\") returned nil"
        )
    }
}
