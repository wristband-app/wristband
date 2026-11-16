//
//  ThreeRingMark.swift
//  wristband
//
//  Three-ring wristband mark drawn from V4Splash.dc.html line 22 SVG geometry.
//  Reusable component: used on Splash (F1-01), Welcome (F1-02), Reveal (F4-03), Share (F8-01).
//
//  Geometry: SVG viewBox 0 0 200 200 → rendered at 132×132pt.
//  Every value is derived from the 132/200 scale factor — no raw points.
//
//  Source SVG values (200-unit space):
//    rx = 68, ry = 24, stroke-width = 22
//    top ellipse:    cx=100, cy=62,  stroke=#141418 (wbInk), rotate(-8°)
//    middle ellipse: cx=100, cy=100, stroke=#FFFFFF (white), rotate(+6°)
//    bottom ellipse: cx=100, cy=138, stroke=#141418 (wbInk), rotate(-6°)
//

import SwiftUI

// MARK: - ThreeRingMark

/// Three horizontal ellipses forming the wristband mark.
///
/// Drawn in SwiftUI from the V4Splash line 22 SVG geometry, scaled from a 200-unit
/// viewBox to the default 132×132pt frame. All geometry is derived from the 132/200
/// scale factor — no raw point sizes.
///
/// This view is decorative: it sets `accessibilityHidden(true)` on itself.
/// Callers that need VoiceOver context should wrap it in an accessibility element.
///
/// Colours and rotation angles are exposed as parameters so the mark can be
/// reused on Welcome (F1-02) with alternate styling if needed.
struct ThreeRingMark: View {

    // MARK: - Parameters (defaults match V4Splash line 22)

    var topStroke: Color = .wbInk
    var middleStroke: Color = .white
    var bottomStroke: Color = .wbInk
    var topRotation: Double = -8
    var middleRotation: Double = 6
    var bottomRotation: Double = -6

    // MARK: - Geometry constants (derived from 132/200 scale)

    private static let markSize: CGFloat = 132
    private static let viewBoxSize: CGFloat = 200
    private static let scale: CGFloat = markSize / viewBoxSize

    /// Nominal ellipse path width (before stroke): 2 × rx × scale.
    private static let ellipseWidth: CGFloat = 2 * 68 * scale          // 89.76 pt

    /// Nominal ellipse path height (before stroke): 2 × ry × scale.
    private static let ellipseHeight: CGFloat = 2 * 24 * scale         // 31.68 pt

    /// Stroke line width: stroke-width × scale.
    private static let strokeWidth: CGFloat = 22 * scale               // 14.52 pt

    /// Vertical offset of the top/bottom ellipse from the container centre.
    /// Derived from (cy_top − cy_mid) × scale = (62 − 100) × scale = −38 × scale.
    private static let ellipseSpacing: CGFloat = 38 * scale            // 25.08 pt

    // MARK: - Body

    var body: some View {
        ZStack {
            // Top ring — wbInk, rotated −8° around its centre.
            ring(stroke: topStroke, rotation: topRotation)
                .offset(y: -Self.ellipseSpacing)

            // Middle ring — white, rotated +6° around its centre.
            ring(stroke: middleStroke, rotation: middleRotation)

            // Bottom ring — wbInk, rotated −6° around its centre.
            ring(stroke: bottomStroke, rotation: bottomRotation)
                .offset(y: Self.ellipseSpacing)
        }
        .frame(width: Self.markSize, height: Self.markSize)
        .accessibilityHidden(true)
    }

    // MARK: - Private

    @ViewBuilder
    private func ring(stroke: Color, rotation: Double) -> some View {
        Ellipse()
            .stroke(stroke, lineWidth: Self.strokeWidth)
            .frame(width: Self.ellipseWidth, height: Self.ellipseHeight)
            .rotationEffect(.degrees(rotation))
    }
}

// MARK: - Previews

#Preview("ThreeRingMark — on paper") {
    ThreeRingMark()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.wbPaper)
}

#Preview("ThreeRingMark — on orange") {
    ThreeRingMark()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.wbOrange)
}
