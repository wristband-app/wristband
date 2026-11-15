//
//  Typography.swift
//  wristband
//
//  Wristband design-system typography tokens.
//  Values from design/v4/screens/V4System.dc.html — Type panel (lines 103–109)
//  and component samples for rowTitle (line 71), heroDay (line 53), meta (line 71).
//
//  Usage:
//    Text("Night Fever")
//        .wbType(.display)
//        .foregroundStyle(Color.wbInk)
//
//  For the wordmark only:
//    Text("wristband")
//        .font(Font.wbWordmark(size: 40))
//

import SwiftUI
import CoreGraphics

// MARK: - WBType

/// Design-system type tokens. Single source of truth for all ten named type styles.
///
/// Each case encodes the exact Plus Jakarta Sans weight, size, line-height, tracking,
/// and Dynamic Type mapping. Callers should use `.wbType(_:)` to apply the full token
/// (font + tracking + line-height) in one call. The `Font` statics (`Font.wbDisplay`,
/// etc.) are available when only the face is needed without tracking or line-height.
///
/// Bagel Fat One is intentionally absent; use `Font.wbWordmark(size:relativeTo:)` for
/// the wordmark and nothing else.
enum WBType: CaseIterable {
    case display, largeTitle, title, headline, body, caption, overline
    case rowTitle, heroDay, meta

    // MARK: - Core token values (source: V4System.dc.html)

    /// Design-specified point size.
    var size: CGFloat {
        switch self {
        case .display:    return 44
        case .largeTitle: return 34
        case .title:      return 20
        case .headline:   return 16
        case .body:       return 15
        case .caption:    return 13
        case .overline:   return 11
        case .rowTitle:   return 14
        case .heroDay:    return 30
        case .meta:       return 13
        }
    }

    /// Design-specified line height.
    ///
    /// SwiftUI has no direct CSS-style `line-height` primitive; apply via
    /// `.lineSpacing(lineHeight - size)`, or use `.wbType(_:)` which does this automatically.
    var lineHeight: CGFloat {
        switch self {
        case .display:    return 46
        case .largeTitle: return 38
        case .title:      return 24
        case .headline:   return 22
        case .body:       return 22
        case .caption:    return 18
        case .overline:   return 14
        case .rowTitle:   return 18
        case .heroDay:    return 30
        case .meta:       return 18
        }
    }

    /// Design-specified letter-spacing in points. Negative values tighten; positive open.
    var tracking: CGFloat {
        switch self {
        case .display:    return -1.6
        case .largeTitle: return -1.1
        case .title:      return -0.4
        case .headline:   return 0
        case .body:       return 0
        case .caption:    return 0
        case .overline:   return 1.2
        case .rowTitle:   return 0.3
        case .heroDay:    return -0.5
        case .meta:       return 0
        }
    }

    /// The Apple Dynamic Type style this token scales with via `UIFontMetrics`.
    var relativeTo: Font.TextStyle {
        switch self {
        case .display:    return .largeTitle
        case .largeTitle: return .largeTitle
        case .title:      return .title3
        case .headline:   return .headline
        case .body:       return .body
        case .caption:    return .footnote
        case .overline:   return .caption2
        case .rowTitle:   return .subheadline
        case .heroDay:    return .title
        case .meta:       return .footnote
        }
    }

    /// PostScript name of the bundled Plus Jakarta Sans static TTF.
    ///
    /// This is the single place the font name strings live. If a TTF's PostScript name
    /// ever diverges from expectation, update here and nowhere else.
    var postScriptName: String {
        switch self {
        case .display, .largeTitle, .title, .overline, .rowTitle, .heroDay:
            return "PlusJakartaSans-ExtraBold"
        case .headline:
            return "PlusJakartaSans-Bold"
        case .meta:
            return "PlusJakartaSans-SemiBold"
        case .body, .caption:
            return "PlusJakartaSans-Medium"
        }
    }

    /// The resolved SwiftUI font with tabular figures applied.
    var font: Font {
        Font.custom(postScriptName, size: size, relativeTo: relativeTo)
            .monospacedDigit()
    }

    /// Line spacing to apply via `.lineSpacing(_:)`: the gap between baseline and descender
    /// of one line and the top of the next. Used internally by `wbType(_:)`.
    fileprivate var lineSpacing: CGFloat { max(0, lineHeight - size) }

    // MARK: - Catalog helpers (TokenCatalogView only)

    /// Swift token name as it appears in code, e.g. `".wbDisplay"`.
    var swiftName: String {
        switch self {
        case .display:    return ".wbDisplay"
        case .largeTitle: return ".wbLargeTitle"
        case .title:      return ".wbTitle"
        case .headline:   return ".wbHeadline"
        case .body:       return ".wbBody"
        case .caption:    return ".wbCaption"
        case .overline:   return ".wbOverline"
        case .rowTitle:   return ".wbRowTitle"
        case .heroDay:    return ".wbHeroDay"
        case .meta:       return ".wbMeta"
        }
    }

    /// CSS/UIFont weight name, e.g. "ExtraBold".
    var weightName: String {
        switch self {
        case .display, .largeTitle, .title, .overline, .rowTitle, .heroDay:
            return "ExtraBold"
        case .headline:
            return "Bold"
        case .meta:
            return "SemiBold"
        case .body, .caption:
            return "Medium"
        }
    }

    /// Sample text for the typography specimen in the token catalog.
    var sampleText: String {
        switch self {
        case .display, .largeTitle, .title:
            return "Night Fever"
        case .headline:
            return "Rogers Place"
        case .body:
            return "Every show deserves a wristband."
        case .caption:
            return "Midway · Last night"
        case .overline:
            return "YOUR RATING"
        case .rowTitle:
            return "FOLK FEST · DAY 2"
        case .heroDay:
            return "07"
        case .meta:
            return "Rogers Place · 2026"
        }
    }

    /// Accessibility description of this style for VoiceOver.
    var accessibilityName: String {
        switch self {
        case .display:    return "Display"
        case .largeTitle: return "Large Title"
        case .title:      return "Title"
        case .headline:   return "Headline"
        case .body:       return "Body"
        case .caption:    return "Caption"
        case .overline:   return "Overline"
        case .rowTitle:   return "Row Title"
        case .heroDay:    return "Hero Day"
        case .meta:       return "Meta"
        }
    }

    /// Formatted tracking value for catalog display: "+1.2", "-1.6", or "0".
    var catalogTracking: String {
        if tracking == 0 { return "0" }
        return String(format: tracking > 0 ? "+%.1f" : "%.1f", tracking)
    }

    /// Meta label for the catalog: "44 / 46 · ExtraBold · -1.6".
    var catalogMeta: String {
        "\(Int(size)) / \(Int(lineHeight)) · \(weightName) · \(catalogTracking)"
    }
}

// MARK: - Font statics

extension Font {
    static let wbDisplay    = WBType.display.font
    static let wbLargeTitle = WBType.largeTitle.font
    static let wbTitle      = WBType.title.font
    static let wbHeadline   = WBType.headline.font
    static let wbBody       = WBType.body.font
    static let wbCaption    = WBType.caption.font
    static let wbOverline   = WBType.overline.font
    static let wbRowTitle   = WBType.rowTitle.font
    static let wbHeroDay    = WBType.heroDay.font
    static let wbMeta       = WBType.meta.font

    /// Bagel Fat One. Use only on the wordmark; size varies by context (splash vs nav title).
    static func wbWordmark(size: CGFloat, relativeTo: Font.TextStyle = .largeTitle) -> Font {
        Font.custom("BagelFatOne-Regular", size: size, relativeTo: relativeTo)
    }
}

// MARK: - wbType modifier

extension View {
    /// Applies the full typography token in one call: font face, letter-spacing, and line-height.
    ///
    /// This is the recommended way to use type tokens anywhere tracking or line-height matters.
    /// For plain single-line labels where only the face is needed, `.font(token.font)` suffices.
    ///
    /// - Note: Colour, text case (uppercase), and foreground style are intentionally **not**
    ///   baked in; callers opt in. Example: `.wbType(.overline).textCase(.uppercase).foregroundStyle(.wbSecondary)`.
    func wbType(_ token: WBType) -> some View {
        self
            .font(token.font)
            .tracking(token.tracking)
            .lineSpacing(token.lineSpacing)
    }
}
