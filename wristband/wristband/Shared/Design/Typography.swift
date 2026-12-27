//
//  Typography.swift
//  wristband
//
//  Wristband design-system typography tokens.
//  Values from design/v4/screens/V4System.dc.html — Type panel (lines 103–109)
//  and component samples for rowTitle (line 71), heroDay (line 53), meta (line 71).
//
//  F0-04 adds ten component-specific tokens matching V4System.dc.html exactly:
//  `stubMonth` (9/12 +1.2, row stub month, lines 66/77/88),
//  `stubDay` (20/20 -0.5, row stub day, line 66),
//  `tileDay` (16/16 ExtraBold 0, DateTile day, line 98),
//  `heroName` (19/22 -0.1, hero event name, line 58),
//  `tileMonth` (9/12 +1.0, DateTile month, line 98),
//  `rowScore` (15/15 ExtraBold 0, row score digit, line 72),
//  `heroScore` (20/20 ExtraBold 0, hero score digit, line 59),
//  `serial` (9/12 ExtraBold +1.4, hero serial label "NO. XXXX", line 58),
//  `heroVenue` (12/16 SemiBold 0, hero venue · year, line 58),
//  `rowVenue` (11/14 SemiBold 0, row venue · year, lines 71/82/93).
//
//  F0-05 adds two button-specific tokens matching V4System.dc.html Controls panel:
//  `buttonLabel` (17/22 Bold 0, primary button label, lines 143–145),
//  `pillLabel` (14/18 Bold 0, pill/row-action label, line 146).
//
//  F1-02 adds two Welcome / intro-screen tokens matching V4Welcome.dc.html:
//  `introBody` (16/24 Medium 0, subtitle/marketing body copy, line 39),
//  `finePrint` (12/17 Medium 0, Terms/Privacy fine-print, line 46).
//
//  F1-04 adds one field-input token matching V4Username.dc.html line 29:
//  `fieldInput` (17/22 SemiBold 0, username text field @ prefix and input, line 29).
//
//  F5-02 adds four Wristband detail tokens (V4Ticket.dc.html): `navTitle`, `noteBody`,
//  `detailNames`, `linkRow`.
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

/// Design-system type tokens. Single source of truth for all twenty-six named type styles.
///
/// Each case encodes the exact Plus Jakarta Sans weight, size, line-height, tracking,
/// and Dynamic Type mapping. Callers should use `.wbType(_:)` to apply the full token
/// (font + tracking + line-height) in one call. The `Font` statics (`Font.wbDisplay`,
/// etc.) are available when only the face is needed without tracking or line-height.
///
/// Bagel Fat One is intentionally absent; use `Font.wbWordmark(size:relativeTo:)` for
/// the wordmark and nothing else.
///
/// Ten component-specific tokens added in F0-04 to match V4System.dc.html exactly.
/// See the file header for the full list and their HTML source lines.
enum WBType: CaseIterable {
    case display, largeTitle, title, headline, body, caption, overline
    case rowTitle, heroDay, meta
    // F0-04 initial: component-specific tokens matching V4System.dc.html lines 66, 66, 98, 58
    case stubMonth, stubDay, tileDay, heroName
    // F0-04 correction 1: DateTile month (line 98 tracking 1.0 ≠ row stubMonth 1.2),
    //   score digit tokens (lines 72 and 59)
    case tileMonth, rowScore, heroScore
    // F0-04 correction 2: serial label (line 58), size-exact venue subtitles (lines 58 and 71)
    case serial, heroVenue, rowVenue
    // F0-05: button-specific tokens (V4System.dc.html Controls panel, lines 143–146)
    case buttonLabel, pillLabel
    // F1-02: Welcome screen tokens (V4Welcome.dc.html)
    case introBody, finePrint
    // F1-04: Username text-field input token (V4Username.dc.html line 29)
    case fieldInput
    // F3-01: 56pt ExtraBold score display (V4Event.dc.html line 42: font-size 56px, font-weight 800, letter-spacing -2.4px)
    case displayBig
    // F4-01: 64pt ExtraBold log-sheet score number (V4Log.dc.html line 46: font-size 64px, font-weight 800, letter-spacing -3px, line-height 54px)
    case logScore
    // F5-01: Profile tokens (V4Profile.dc.html)
    case profileName, profileHandle, profileCount, statValue, statLabel
    case tasteLabel, tasteValue, groupTitle, importTitle, controlLabel
    // F5-02: Wristband detail tokens (V4Ticket.dc.html)
    case navTitle, noteBody, detailNames, linkRow
    // F7-02: Feed tokens (V4Home.dc.html lines 38, 39, 59; V4States.dc.html line 27)
    case feedName, feedAction, avatarSmall, posterTitle, posterChipDay, posterChipDate, emptyTitle
    // F7-04: Activity rows (V4Activity)
    case activityText, activityName, avatarMedium
    // F7-05: Friend profile (V4Friend): wide Following button 15/700, score digits 13/800
    case wideButtonLabel, metaStrong
    // F8-01: Share (V4Share): export-canvas score/name/meta/mini score+suffix, action labels
    case shareScore, shareName, shareMeta, shareMiniScore, shareMiniSuffix, shareAction
    // F9-01: Intro slides (V4Intro2): 220px numeral, 14/800 rank + avatar initials (V4Intro3), 17/800 rank score
    case introNumeral, introRank, introScore
    // F9-03: Artists step (V4Artists): disc monogram 26/800 -0.5, label 13/700
    case artistMonogram, artistLabel
    // Explore map pin time/name label (V6ExploreEvent line 162: 12px/800)
    case pinLabel
    // Explore cluster capsule count (V6Explore line 51: 11px/800, no tracking)
    case clusterCount
    // Explore cards (V6Explore): card title, date chip month/day, sort menu label
    case exploreCardTitle, exploreDateMonth, exploreDateDay, exploreSort, exploreRow
    // v8: the three figures beside the stack
    case bigStat
    // v8 Reveal: "Collected."
    case revealTitle

    // MARK: - Core token values (source: V4System.dc.html)

    /// Design-specified point size.
    var size: CGFloat {
        switch self {
        case .display:    return 46 // v8
        case .largeTitle: return 36 // v8
        case .title:      return 20
        case .headline:   return 16
        case .body:       return 15
        case .caption:    return 13
        case .overline:   return 11
        case .rowTitle:   return 14
        case .heroDay:    return 30
        case .meta:       return 13
        // F0-04: V4System.dc.html lines 66 (9px), 66 (20px), 98 (16px), 58 (19px)
        case .stubMonth:  return 9
        case .stubDay:    return 20
        case .tileDay:    return 16
        case .heroName:   return 19
        // F0-04 correction 1: V4System line 98 (9px tile month), line 72 (15px), line 59 (20px)
        case .tileMonth:  return 9
        case .rowScore:   return 24 // v8
        case .heroScore:  return 30 // v8
        // F0-04 correction 2: V4System line 58 (9px serial), line 58 (12px hero venue), line 71 (11px row venue)
        case .serial:     return 9
        case .heroVenue:  return 12
        case .rowVenue:   return 11
        // F0-05: V4System lines 143–145 (17px primary button), line 146 (14px pill)
        case .buttonLabel: return 17
        case .pillLabel:   return 14
        // F1-02: V4Welcome.dc.html line 39 (16px subtitle), line 46 (12px fine-print)
        case .introBody:  return 16
        case .finePrint:  return 12
        // F1-04: V4Username.dc.html line 29 (17px text field)
        case .fieldInput: return 17
        // F3-01: V4Event.dc.html line 42 (56px score display)
        case .displayBig: return 64 // v8
        // F4-01: V4Log.dc.html line 46 (64px log-sheet score)
        case .logScore:   return 148 // v8
        // F5-01: V4Profile.dc.html
        case .profileName:   return 26 // v8
        case .profileHandle: return 14
        case .profileCount:  return 14
        case .statValue:     return 26 // v8
        case .statLabel:     return 12
        case .tasteLabel:    return 11
        case .tasteValue:    return 17
        case .groupTitle:    return 17
        case .importTitle:   return 15
        case .controlLabel:  return 13
        // F5-02: V4Ticket top bar title 15px, note 17px, With names 14px, link row 16px
        case .navTitle:      return 15
        case .noteBody:      return 17
        case .detailNames:   return 14
        case .linkRow:       return 16
        // F7-02: V4Home lines 59 (14/14/13), 39 (17), 38 (11/13); V4States line 27 (28)
        case .feedName, .feedAction: return 14
        case .avatarSmall:           return 13
        case .posterTitle:           return 17
        case .posterChipDay:         return 11
        case .posterChipDate:        return 13
        case .emptyTitle:            return 36 // v8
        case .activityText, .activityName: return 15
        case .avatarMedium:          return 16
        case .wideButtonLabel:       return 15 // V4Friend: Following 15px/700
        case .metaStrong:            return 13 // V4Friend: score digits 13px/800
        case .shareScore:            return 100 // v8
        case .shareName:             return 12 // V4Share: 12px
        case .shareMeta:             return 9  // V4Share: 9px
        case .shareMiniScore:        return 26 // V4Share: 26px
        case .shareMiniSuffix:       return 10 // V4Share: 10px
        case .shareAction:           return 12 // V4Share: 12px
        case .introNumeral:          return 220 // V4Intro2: 220px
        case .introRank:             return 14  // V4Intro2 rank 14px; V4Intro3 avatar initials 14px
        case .introScore:            return 17  // V4Intro2: score 17px
        case .artistMonogram:        return 26  // V4Artists: 26px
        case .artistLabel:           return 13  // V4Artists: 13px
        case .pinLabel:              return 12  // V6ExploreEvent line 162
        case .clusterCount:          return 11  // V6Explore line 51
        case .exploreCardTitle:      return 18  // V6Explore card title
        case .exploreDateMonth:      return 12  // V6Explore date chip month
        case .exploreDateDay:        return 15  // V6Explore date chip day
        case .exploreSort:           return 15  // V6Explore sort label
        case .bigStat:               return 40  // v8 Stack
        case .revealTitle:           return 68  // v8 Reveal
        case .exploreRow:            return 15  // V6ExploreEvent detail row title
        }
    }

    /// Design-specified line height.
    ///
    /// SwiftUI has no direct CSS-style `line-height` primitive; apply via
    /// `.lineSpacing(lineHeight - size)`, or use `.wbType(_:)` which does this automatically.
    var lineHeight: CGFloat {
        switch self {
        case .display:    return 48 // v8
        case .largeTitle: return 38 // v8
        case .title:      return 24
        case .headline:   return 22
        case .body:       return 22
        case .caption:    return 18
        case .overline:   return 14
        case .rowTitle:   return 18
        case .heroDay:    return 30
        case .meta:       return 18
        case .stubMonth:  return 12
        case .stubDay:    return 20
        case .tileDay:    return 16
        case .heroName:   return 22
        case .tileMonth:  return 12
        case .rowScore:   return 24 // v8
        case .heroScore:  return 30 // v8
        case .serial:     return 12
        case .heroVenue:  return 16
        case .rowVenue:   return 14
        // F0-05: V4System lines 143–145 (22px line-height), line 146 (18px)
        case .buttonLabel: return 22
        case .pillLabel:   return 18
        // F1-02: V4Welcome line 39 (24px), line 46 (17px)
        case .introBody:  return 24
        case .finePrint:  return 17
        // F1-04: V4Username line 29 — same line-height as buttonLabel (also 17pt)
        case .fieldInput: return 22
        // F3-01: V4Event line 42 (line-height 52px — tighter than size for large display numerals)
        case .displayBig: return 56 // v8
        // F4-01: V4Log line 46 (line-height 54px — tighter than size for the log-sheet score)
        case .logScore:   return 136 // v8
        case .profileName:   return 30 // v8
        case .profileHandle: return 20
        case .profileCount:  return 20
        case .statValue:     return 30 // v8
        case .statLabel:     return 16
        case .tasteLabel:    return 14
        case .tasteValue:    return 22
        case .groupTitle:    return 22
        case .importTitle:   return 20
        case .controlLabel:  return 18
        case .navTitle:      return 20
        case .noteBody:      return 26 // V4Ticket note line-height 26px
        case .detailNames:   return 20
        case .linkRow:       return 22
        case .feedName, .feedAction: return 20
        case .avatarSmall:           return 16
        case .posterTitle:           return 20 // V4Home line 39 line-height 20px
        case .posterChipDay:         return 14
        case .posterChipDate:        return 16
        case .emptyTitle:            return 38 // v8
        case .activityText, .activityName: return 20 // V4Activity line-height 20px
        case .avatarMedium:          return 16 // V4Activity avatar: no explicit line-height, matches size
        case .wideButtonLabel:       return 20
        case .metaStrong:            return 18
        case .shareScore:            return 90 // v8
        case .shareName:             return 15
        case .shareMeta:             return 12
        case .shareMiniScore:        return 26 // V4Share: line-height 26px
        case .shareMiniSuffix:       return 12
        case .shareAction:           return 15
        case .introNumeral:          return 190 // V4Intro2: line-height 190px
        case .introRank:             return 14
        case .introScore:            return 17
        case .artistMonogram:        return 26
        case .artistLabel:           return 16 // V4Artists: line-height 16px
        case .pinLabel:              return 16
        case .clusterCount:          return 14
        case .exploreCardTitle:      return 24
        case .exploreDateMonth:      return 16
        case .exploreDateDay, .exploreSort, .exploreRow: return 20
        case .bigStat:               return 40
        case .revealTitle:           return 70
        }
    }

    /// Design-specified letter-spacing in points. Negative values tighten; positive open.
    var tracking: CGFloat {
        switch self {
        case .display:    return -1.61 // v8
        case .largeTitle: return -1.26 // v8
        case .title:      return -0.4
        case .headline:   return 0
        case .body:       return 0
        case .caption:    return 0
        case .overline:   return 1.2
        case .rowTitle:   return 0.3
        case .heroDay:    return -0.5
        case .meta:       return 0
        case .stubMonth:  return 1.2  // V4System lines 66, 77, 88: letter-spacing: 1.2px (row stub month)
        case .stubDay:    return -0.5 // V4System line 66: letter-spacing: -0.5px
        case .tileDay:    return 0
        case .heroName:   return -0.1 // V4System line 58: letter-spacing: -0.1px
        case .tileMonth:  return 1.0  // V4System line 98: letter-spacing: 1px (DateTile month)
        case .rowScore:   return -0.84 // v8
        case .heroScore:  return -1.05 // v8
        case .serial:     return 1.4  // V4System line 58: letter-spacing: 1.4px ("NO. 0024")
        case .heroVenue:  return 0    // V4System line 58: no explicit tracking
        case .rowVenue:   return 0    // V4System lines 71, 82, 93: no explicit tracking
        case .buttonLabel: return 0   // V4System lines 143–145: no letter-spacing
        case .pillLabel:   return 0   // V4System line 146: no letter-spacing
        case .introBody:  return 0  // V4Welcome line 39: no letter-spacing
        case .finePrint:  return 0  // V4Welcome line 46: no letter-spacing
        case .fieldInput: return 0  // V4Username line 29: no letter-spacing
        case .displayBig: return -2.24 // v8
        case .logScore:   return -5.18 // v8
        case .profileName:   return -0.91 // v8
        case .profileHandle: return 0
        case .profileCount:  return 0
        case .statValue:     return -0.91 // v8
        case .statLabel:     return 0
        case .tasteLabel:    return 0
        case .tasteValue:    return -0.3
        case .groupTitle:    return -0.2
        case .importTitle:   return 0
        case .controlLabel:  return 0
        case .navTitle, .noteBody, .detailNames, .linkRow: return 0
        case .feedName, .feedAction, .avatarSmall, .posterChipDate: return 0
        case .posterTitle:   return -0.3 // V4Home line 39
        case .posterChipDay: return 0.6  // V4Home line 38
        case .emptyTitle:    return -1.26 // v8
        case .activityText, .activityName, .avatarMedium: return 0 // V4Activity: no letter-spacing
        case .wideButtonLabel, .metaStrong: return 0 // V4Friend: no letter-spacing
        case .shareScore:    return -3.5 // v8
        case .shareName, .shareMeta, .shareMiniScore, .shareMiniSuffix, .shareAction: return 0
        case .introNumeral:  return -14 // V4Intro2: letter-spacing -14px
        case .introRank, .introScore: return 0
        case .artistMonogram: return -0.5 // V4Artists: letter-spacing -0.5px
        case .artistLabel:    return 0
        case .pinLabel, .clusterCount: return 0
        case .exploreCardTitle: return -0.3
        case .exploreDateMonth: return 0.8
        case .exploreDateDay, .exploreSort, .exploreRow: return 0
        case .bigStat:       return -1.4
        case .revealTitle:   return -2.38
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
        case .stubMonth:  return .caption2
        case .stubDay:    return .title3
        case .tileDay:    return .headline
        case .heroName:   return .title3
        case .tileMonth:  return .caption2
        case .rowScore:   return .body
        case .heroScore:  return .title3
        case .serial:     return .caption2
        case .heroVenue:  return .caption
        case .rowVenue:   return .caption2
        // F0-05: headline pairing for primary buttons; subheadline for pills
        case .buttonLabel: return .headline
        case .pillLabel:   return .subheadline
        // F1-02: 16pt intro body scales with .body; 12pt fine-print scales with .caption
        case .introBody:  return .body
        case .finePrint:  return .caption
        // F1-04: 17pt field input scales with .headline (same pairing as buttonLabel)
        case .fieldInput: return .headline
        // F3-01: 56pt score display scales with .largeTitle (same pairing as .display)
        case .displayBig: return .largeTitle
        // F4-01: 64pt log-sheet score scales with .largeTitle (same pairing as .display and .displayBig)
        case .logScore:   return .largeTitle
        case .profileName:   return .title2
        case .profileHandle: return .subheadline
        case .profileCount:  return .subheadline
        case .statValue:     return .title2
        case .statLabel:     return .caption
        case .tasteLabel:    return .caption2
        case .tasteValue:    return .headline
        case .groupTitle:    return .headline
        case .importTitle:   return .body
        case .controlLabel:  return .footnote
        case .navTitle:      return .headline
        case .noteBody:      return .body
        case .detailNames:   return .subheadline
        case .linkRow:       return .callout
        case .feedName, .feedAction: return .subheadline
        case .avatarSmall:           return .footnote
        case .posterTitle:           return .headline
        case .posterChipDay:         return .caption2
        case .posterChipDate:        return .footnote
        case .emptyTitle:            return .title
        case .activityText, .activityName: return .body
        case .avatarMedium:          return .headline
        case .wideButtonLabel:       return .subheadline
        case .metaStrong:            return .footnote
        case .shareScore:            return .largeTitle
        case .shareName, .shareAction: return .caption
        case .shareMeta, .shareMiniSuffix: return .caption2
        case .shareMiniScore:        return .title2
        case .introNumeral:          return .largeTitle
        case .introRank:             return .footnote
        case .introScore:            return .headline
        case .artistMonogram:        return .title2
        case .artistLabel:           return .footnote
        case .pinLabel:              return .caption
        case .clusterCount:          return .caption2
        case .exploreCardTitle:      return .headline
        case .exploreDateMonth:      return .caption
        case .exploreDateDay, .exploreSort, .exploreRow: return .body
        case .bigStat, .revealTitle: return .largeTitle
        }
    }

    /// PostScript name of the bundled Plus Jakarta Sans static TTF.
    ///
    /// This is the single place the font name strings live. If a TTF's PostScript name
    /// ever diverges from expectation, update here and nowhere else.
    var postScriptName: String {
        switch self {
        // v8: titles and scores
        case .display, .largeTitle, .rowScore, .heroScore, .displayBig, .logScore, .profileName, .statValue,
             .emptyTitle, .shareScore, .posterTitle, .introNumeral, .introScore, .shareMiniScore, .bigStat, .revealTitle:
            return "BricolageGrotesque-36ptExtraBold"
        case .title, .overline, .rowTitle, .heroDay,
             .stubMonth, .stubDay, .tileDay, .heroName,
             .tileMonth,
             .serial,
             .profileCount, .tasteValue, .groupTitle,  // F5-01
             .avatarSmall, .posterChipDay, .posterChipDate,  // F7-02
             .avatarMedium,  // F7-04: ExtraBold (800) per V4Activity avatar
             .metaStrong,    // F7-05: ExtraBold (800) per V4Friend score digits
             .shareName, .shareMiniSuffix,  // F8-01: ExtraBold (800) per V4Share
             .introRank,  // F9-01: ExtraBold (800) per V4Intro2/3
             .artistMonogram,  // F9-03: ExtraBold (800) per V4Artists
             .pinLabel,  // ExtraBold (800) per V6ExploreEvent line 162
             .clusterCount,  // ExtraBold (800) per V6Explore line 51
             .exploreCardTitle, .exploreDateMonth, .exploreDateDay:  // ExtraBold (800) per V6Explore
            return "PlusJakartaSans-ExtraBold"
        case .headline,
             .buttonLabel, .pillLabel,  // F0-05: Bold (700) per V4System lines 143–146
             .importTitle, .controlLabel,  // F5-01
             .navTitle,  // F5-02: Bold (700) per V4Ticket top bar
             .feedName,  // F7-02: Bold (700) per V4Home line 59
             .activityName,  // F7-04: Bold (700) per V4Activity
             .wideButtonLabel,  // F7-05: Bold (700) per V4Friend Following
             .artistLabel:  // F9-03: Bold (700) per V4Artists
            return "PlusJakartaSans-Bold"
        case .meta, .heroVenue, .rowVenue,
             .fieldInput, // F1-04: SemiBold (600) per V4Username line 29 font-weight: 600
             .statLabel, .tasteLabel,  // F5-01
             .detailNames, .linkRow,  // F5-02: SemiBold (600) per V4Ticket
             .shareMeta, .shareAction,  // F8-01: SemiBold (600) per V4Share
             .exploreSort, .exploreRow:  // SemiBold (600) per V6Explore
            return "PlusJakartaSans-SemiBold"
        case .body, .caption,
             .introBody, .finePrint,  // F1-02: Medium (500) per V4Welcome lines 39, 46
             .profileHandle,          // F5-01
             .noteBody,               // F5-02: Medium (500) per V4Ticket note
             .feedAction,             // F7-02: Medium (500) per V4Home line 59
             .activityText:           // F7-04: Medium (500) per V4Activity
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

    // MARK: - Test helpers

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
        case .stubMonth:  return ".wbStubMonth"
        case .stubDay:    return ".wbStubDay"
        case .tileDay:    return ".wbTileDay"
        case .heroName:   return ".wbHeroName"
        case .tileMonth:  return ".wbTileMonth"
        case .rowScore:   return ".wbRowScore"
        case .heroScore:  return ".wbHeroScore"
        case .serial:      return ".wbSerial"
        case .heroVenue:   return ".wbHeroVenue"
        case .rowVenue:    return ".wbRowVenue"
        case .buttonLabel: return ".wbButtonLabel"
        case .pillLabel:   return ".wbPillLabel"
        // F1-02
        case .introBody:   return ".wbIntroBody"
        case .finePrint:   return ".wbFinePrint"
        // F1-04
        case .fieldInput:  return ".wbFieldInput"
        // F3-01
        case .displayBig:  return ".wbDisplayBig"
        // F4-01
        case .logScore:    return ".wbLogScore"
        // F5-01
        case .profileName:   return ".wbProfileName"
        case .profileHandle: return ".wbProfileHandle"
        case .profileCount:  return ".wbProfileCount"
        case .statValue:     return ".wbStatValue"
        case .statLabel:     return ".wbStatLabel"
        case .tasteLabel:    return ".wbTasteLabel"
        case .tasteValue:    return ".wbTasteValue"
        case .groupTitle:    return ".wbGroupTitle"
        case .importTitle:   return ".wbImportTitle"
        case .controlLabel:  return ".wbControlLabel"
        // F5-02
        case .navTitle:      return ".wbNavTitle"
        case .noteBody:      return ".wbNoteBody"
        case .detailNames:   return ".wbDetailNames"
        case .linkRow:       return ".wbLinkRow"
        // F7-02
        case .feedName:       return ".wbFeedName"
        case .feedAction:     return ".wbFeedAction"
        case .avatarSmall:    return ".wbAvatarSmall"
        case .posterTitle:    return ".wbPosterTitle"
        case .posterChipDay:  return ".wbPosterChipDay"
        case .posterChipDate: return ".wbPosterChipDate"
        case .emptyTitle:     return ".wbEmptyTitle"
        // F7-04
        case .activityText:   return ".wbActivityText"
        case .activityName:   return ".wbActivityName"
        case .avatarMedium:   return ".wbAvatarMedium"
        case .wideButtonLabel: return ".wbWideButtonLabel"
        case .metaStrong:     return ".wbMetaStrong"
        case .shareScore:     return ".wbShareScore"
        case .shareName:      return ".wbShareName"
        case .shareMeta:      return ".wbShareMeta"
        case .shareMiniScore: return ".wbShareMiniScore"
        case .shareMiniSuffix: return ".wbShareMiniSuffix"
        case .shareAction:    return ".wbShareAction"
        case .introNumeral:   return ".wbIntroNumeral"
        case .introRank:      return ".wbIntroRank"
        case .introScore:     return ".wbIntroScore"
        case .artistMonogram: return ".wbArtistMonogram"
        case .artistLabel:    return ".wbArtistLabel"
        case .pinLabel:       return ".wbPinLabel"
        case .clusterCount:   return ".wbClusterCount"
        case .exploreCardTitle: return ".wbExploreCardTitle"
        case .exploreDateMonth: return ".wbExploreDateMonth"
        case .exploreDateDay:   return ".wbExploreDateDay"
        case .exploreSort:      return ".wbExploreSort"
        case .exploreRow:       return ".wbExploreRow"
        case .bigStat:          return ".wbBigStat"
        case .revealTitle:      return ".wbRevealTitle"
        }
    }

    /// CSS/UIFont weight name, e.g. "ExtraBold".
    var weightName: String {
        switch self {
        case .display, .largeTitle, .rowScore, .heroScore, .displayBig, .logScore, .profileName, .statValue,
             .emptyTitle, .shareScore, .posterTitle, .introNumeral, .introScore, .shareMiniScore, .bigStat, .revealTitle:
            return "ExtraBold"
        case .title, .overline, .rowTitle, .heroDay,
             .stubMonth, .stubDay, .tileDay, .heroName,
             .tileMonth,
             .serial,
             .profileCount, .tasteValue, .groupTitle,  // F5-01
             .avatarSmall, .posterChipDay, .posterChipDate,  // F7-02
             .avatarMedium,  // F7-04
             .metaStrong,    // F7-05
             .shareName, .shareMiniSuffix,  // F8-01
             .introRank,  // F9-01
             .artistMonogram,  // F9-03
             .pinLabel, .clusterCount,
             .exploreCardTitle, .exploreDateMonth, .exploreDateDay:
            return "ExtraBold"
        case .headline,
             .buttonLabel, .pillLabel,
             .importTitle, .controlLabel,  // F5-01
             .navTitle,  // F5-02
             .feedName,  // F7-02
             .activityName,  // F7-04
             .wideButtonLabel,  // F7-05
             .artistLabel:  // F9-03
            return "Bold"
        case .meta, .heroVenue, .rowVenue, .fieldInput,
             .statLabel, .tasteLabel,  // F5-01
             .detailNames, .linkRow,  // F5-02
             .shareMeta, .shareAction,  // F8-01
             .exploreSort, .exploreRow:
            return "SemiBold"
        case .body, .caption,
             .introBody, .finePrint,  // F1-02
             .profileHandle,          // F5-01
             .noteBody,               // F5-02
             .feedAction,             // F7-02
             .activityText:           // F7-04
            return "Medium"
        }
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
    // F0-04 initial
    static let wbStubMonth  = WBType.stubMonth.font
    static let wbStubDay    = WBType.stubDay.font
    static let wbTileDay    = WBType.tileDay.font
    static let wbHeroName   = WBType.heroName.font
    // F0-04 correction 1
    static let wbTileMonth  = WBType.tileMonth.font
    static let wbRowScore   = WBType.rowScore.font
    static let wbHeroScore  = WBType.heroScore.font
    // F0-04 correction 2
    static let wbSerial     = WBType.serial.font
    static let wbHeroVenue  = WBType.heroVenue.font
    static let wbRowVenue   = WBType.rowVenue.font
    // F0-05: button-specific tokens (V4System.dc.html lines 143–146)
    static let wbButtonLabel = WBType.buttonLabel.font
    static let wbPillLabel   = WBType.pillLabel.font
    // F1-02: Welcome screen tokens (V4Welcome.dc.html)
    static let wbIntroBody = WBType.introBody.font
    static let wbFinePrint = WBType.finePrint.font
    // F1-04: Username text-field input token (V4Username.dc.html line 29)
    static let wbFieldInput = WBType.fieldInput.font
    // F3-01: score display token (V4Event.dc.html line 42)
    static let wbDisplayBig = WBType.displayBig.font
    // F4-01: log-sheet score token (V4Log.dc.html line 46)
    static let wbLogScore   = WBType.logScore.font
    // F5-01: Profile tokens (V4Profile.dc.html)
    static let wbProfileName   = WBType.profileName.font
    static let wbProfileHandle = WBType.profileHandle.font
    static let wbProfileCount  = WBType.profileCount.font
    static let wbStatValue     = WBType.statValue.font
    static let wbStatLabel     = WBType.statLabel.font
    static let wbTasteLabel    = WBType.tasteLabel.font
    static let wbTasteValue    = WBType.tasteValue.font
    static let wbGroupTitle    = WBType.groupTitle.font
    static let wbImportTitle   = WBType.importTitle.font
    static let wbControlLabel  = WBType.controlLabel.font
    // F5-02: Wristband detail tokens (V4Ticket.dc.html)
    static let wbNavTitle      = WBType.navTitle.font
    static let wbNoteBody      = WBType.noteBody.font
    static let wbDetailNames   = WBType.detailNames.font
    static let wbLinkRow       = WBType.linkRow.font
    // F7-02: Feed tokens (V4Home.dc.html, V4States.dc.html)
    static let wbFeedName       = WBType.feedName.font
    static let wbFeedAction     = WBType.feedAction.font
    static let wbAvatarSmall    = WBType.avatarSmall.font
    static let wbPosterTitle    = WBType.posterTitle.font
    static let wbPosterChipDay  = WBType.posterChipDay.font
    static let wbPosterChipDate = WBType.posterChipDate.font
    static let wbEmptyTitle     = WBType.emptyTitle.font
    // F7-04: Activity tokens (V4Activity.dc.html)
    static let wbActivityText   = WBType.activityText.font
    static let wbActivityName   = WBType.activityName.font
    static let wbAvatarMedium   = WBType.avatarMedium.font
    // F7-05: Friend profile tokens (V4Friend.dc.html)
    static let wbWideButtonLabel = WBType.wideButtonLabel.font
    static let wbMetaStrong      = WBType.metaStrong.font
    // F8-01: Share tokens (V4Share.dc.html)
    static let wbShareScore      = WBType.shareScore.font
    static let wbShareName       = WBType.shareName.font
    static let wbShareMeta       = WBType.shareMeta.font
    static let wbShareMiniScore  = WBType.shareMiniScore.font
    static let wbShareMiniSuffix = WBType.shareMiniSuffix.font
    static let wbShareAction     = WBType.shareAction.font
    // F9-01: Intro slides (V4Intro2/3)
    static let wbIntroNumeral    = WBType.introNumeral.font
    static let wbIntroRank       = WBType.introRank.font
    static let wbIntroScore      = WBType.introScore.font
    // F9-03: Artists step (V4Artists)
    static let wbArtistMonogram  = WBType.artistMonogram.font
    static let wbArtistLabel     = WBType.artistLabel.font
    static let wbPinLabel        = WBType.pinLabel.font
    static let wbClusterCount    = WBType.clusterCount.font
    static let wbExploreCardTitle = WBType.exploreCardTitle.font
    static let wbExploreDateMonth = WBType.exploreDateMonth.font
    static let wbExploreDateDay  = WBType.exploreDateDay.font
    static let wbExploreSort     = WBType.exploreSort.font
    static let wbExploreRow      = WBType.exploreRow.font
    static let wbBigStat         = WBType.bigStat.font
    static let wbRevealTitle     = WBType.revealTitle.font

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
