//
//  ExplorePanelLayout.swift
//  wristband
//
//  Pure geometry for the Explore bottom panel (issue #155): the three detent heights, the
//  rubber band past the ends, and snapping by projected end. No SwiftUI, so it is unit-tested.
//  Source: docs/design/explore/V6Explore.dc.html (sheet drag, rubber band c = 0.55, dim = 300).
//

import CoreGraphics

enum ExplorePanelDetent: CaseIterable, Sendable {
    case peek, middle, full
}

struct ExplorePanelLayout: Equatable {

    /// The middle height as a share of Explore's safe-area height (the spec's `.fraction(0.45)`).
    static let middleFraction: CGFloat = 0.45
    static let rubberBandCoefficient: CGFloat = 0.55
    static let rubberBandDimension: CGFloat = 300
    /// A release faster than this (points per second) settles with the flick spring.
    static let flickVelocity: CGFloat = 500
    /// Room between the pinned search bar and the full-height panel.
    static let fullGap = Spacing.xs

    let peek: CGFloat
    let middle: CGFloat
    let full: CGFloat

    /// `availableHeight` is Explore's safe-area height (status bar to tab bar); `searchBandHeight`
    /// is the pinned search bar and filter row band. Clamped so that peek <= middle <= full.
    init(availableHeight: CGFloat, searchBandHeight: CGFloat, scaledPeek: CGFloat) {
        full = max(0, availableHeight - searchBandHeight - Self.fullGap)
        middle = min(availableHeight * Self.middleFraction, full)
        peek = min(scaledPeek, middle)
    }

    /// How far the keyboard covers the bottom of Explore: `contentMaxY` is Explore's bottom edge and
    /// `keyboardMinY` the keyboard's top edge, both in global coordinates.
    static func keyboardLift(contentMaxY: CGFloat, keyboardMinY: CGFloat) -> CGFloat {
        max(0, contentMaxY - keyboardMinY)
    }

    /// The tallest the panel may be with the keyboard up, so it never reaches the search band.
    func maxHeight(keyboardLift: CGFloat) -> CGFloat {
        max(peek, full - keyboardLift)
    }

    func height(for detent: ExplorePanelDetent) -> CGFloat {
        switch detent {
        case .peek: peek
        case .middle: middle
        case .full: full
        }
    }

    /// The live height while the finger has moved `dragTranslation` points down from `detent`
    /// (negative is up). Past peek or full it rubber-bands.
    func height(for detent: ExplorePanelDetent, dragTranslation: CGFloat) -> CGFloat {
        height(fromHeight: height(for: detent), dragTranslation: dragTranslation)
    }

    /// The same, from any starting height (the panel's on-screen height when grabbed mid-spring).
    func height(fromHeight origin: CGFloat, dragTranslation: CGFloat) -> CGFloat {
        let raw = origin - dragTranslation
        if raw > full { return full + Self.rubberBand(raw - full) }
        if raw < peek { return peek - Self.rubberBand(peek - raw) }
        return raw
    }

    /// The detent nearest to where the drag would end, projected with `predictedEndTranslation`.
    func detent(from detent: ExplorePanelDetent, predictedEndTranslation: CGFloat) -> ExplorePanelDetent {
        self.detent(fromHeight: height(for: detent), predictedEndTranslation: predictedEndTranslation)
    }

    /// The same, from any starting height.
    func detent(fromHeight origin: CGFloat, predictedEndTranslation: CGFloat) -> ExplorePanelDetent {
        let projected = min(max(origin - predictedEndTranslation, peek), full)
        return ExplorePanelDetent.allCases.min {
            abs(height(for: $0) - projected) < abs(height(for: $1) - projected)
        } ?? .middle
    }

    /// 0 at the middle height or lower, 1 at full: how opaque the search-band backdrop is.
    func fullProgress(height: CGFloat) -> Double {
        guard full > middle else { return height >= full ? 1 : 0 }
        return Double(min(max((height - middle) / (full - middle), 0), 1))
    }

    static func usesFlick(velocity: CGFloat) -> Bool {
        abs(velocity) > flickVelocity
    }

    private static func rubberBand(_ over: CGFloat) -> CGFloat {
        over * rubberBandDimension * rubberBandCoefficient / (rubberBandDimension + rubberBandCoefficient * over)
    }
}

// MARK: - ExploreTabBarInset

/// Hiding the tab bar shrinks Explore's bottom safe area, which would re-centre the map. These two pure
/// functions keep that inset as if the bar were always showing.
enum ExploreTabBarInset {

    nonisolated struct Sample: Equatable, Sendable {
        var bottom: CGFloat
        var width: CGFloat
    }

    /// Extra bottom padding that puts back what the hidden tab bar took away.
    static func compensation(stable: CGFloat, live: CGFloat) -> CGFloat { max(0, stable - live) }

    /// The inset to keep: while the bar is hidden, the last one seen with it showing; while it shows, the
    /// larger of the two; after a width change (rotation) with the bar showing, the new value.
    static func nextStable(stable: CGFloat, live: Sample, previousWidth: CGFloat, tabBarHidden: Bool) -> CGFloat {
        if tabBarHidden { return stable }
        if live.width != previousWidth { return live.bottom }
        return max(stable, live.bottom)
    }
}
