//
//  Spacing.swift
//  wristband
//
//  Spacing tokens for the Wristband design system (4pt grid).
//  Token table: .pipeline/f0-design-tokens/spec.md
//

import CoreGraphics

/// Spacing constants on the 4pt grid.
/// Use an uninhabited enum as a namespace to prevent accidental instantiation.
enum Spacing {
    /// 4pt — minimum grid unit.
    static let xxs: CGFloat = 4
    /// 8pt
    static let xs: CGFloat = 8
    /// 12pt — tight intra-group spacing.
    static let sm: CGFloat = 12
    /// 16pt
    static let md: CGFloat = 16
    /// 20pt — standard side margins everywhere.
    static let lg: CGFloat = 20
    /// 24pt — standard between-section spacing.
    static let xl: CGFloat = 24
    /// 32pt — large between-section spacing.
    static let xxl: CGFloat = 32
    /// 28pt — standard gap between major sheet sections (V4SearchStart.dc.html inter-section margin).
    static let section: CGFloat = 28
    /// 44pt — minimum touch target height.
    static let touchTarget: CGFloat = 44
    /// 36pt — how far a feed post's band rides up over its photo: half a 64pt band and its 4pt white edge.
    static let bandOverlap: CGFloat = 36
    /// 52pt — minimum height of a full-screen step's top bar.
    static let topBar: CGFloat = 52
    /// 28pt — the numbered circle beside a getting started step. Scale it with Dynamic Type.
    static let stepMark: CGFloat = 28
}

/// Outline widths in points, independent of the spacing grid.
enum StrokeWidth {
    static let storyRing: CGFloat = 3
    static let stepMark: CGFloat = 2
}
