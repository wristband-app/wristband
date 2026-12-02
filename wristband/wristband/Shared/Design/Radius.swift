//
//  Radius.swift
//  wristband
//
//  Corner-radius tokens for the Wristband design system.
//  Always use .continuous corner style with these values.
//  Token table: .pipeline/f0-design-tokens/spec.md
//

import CoreGraphics

/// Corner-radius constants. Use `.continuous` corner style.
/// Use an uninhabited enum as a namespace to prevent accidental instantiation.
enum Radius {
    /// 10pt — row-size wristband, date tile, stub.
    static let row: CGFloat = 10
    /// 10pt — Explore filter chips and the Friends going badge (V6Explore).
    static let chip: CGFloat = 10
    /// 12pt — text fields.
    static let field: CGFloat = 12
    /// 14pt — hero-size wristband.
    static let hero: CGFloat = 14
    /// 16pt — posters and artwork.
    static let poster: CGFloat = 16
    /// 20pt — Share layout tiles (V4Share).
    static let shareTile: CGFloat = 20
    /// 28pt — sheets.
    static let sheet: CGFloat = 28
    // Note: capsule buttons use SwiftUI's Capsule() shape, not a Radius token.
}
