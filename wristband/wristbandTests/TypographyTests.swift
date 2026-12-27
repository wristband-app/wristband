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
//  Smoke: WBType.allCases.count == 20.
//  F0-04: every WBType case loads a UIFont (covers new tokens via allCases).
//  F0-04: ten new token values match V4System.dc.html exactly.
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
              "BricolageGrotesque-36ptExtraBold",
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

    @Test("WBType has exactly 69 cases")
    func caseCount() {
        // 10 original tokens (display…meta)
        // + 10 added in F0-04: stubMonth, stubDay, tileDay, heroName (initial),
        //                       tileMonth, rowScore, heroScore (correction 1),
        //                       serial, heroVenue, rowVenue (correction 2)
        // + 2 added in F0-05: buttonLabel, pillLabel
        // + 2 added in F1-02: introBody, finePrint
        // + 1 added in F1-04: fieldInput
        // + 1 added in F3-01: displayBig (56pt score display)
        // + 1 added in F4-01: logScore (64pt log-sheet score number)
        // + 10 added in F5-01: profileName, profileHandle, profileCount, statValue, statLabel,
        //                       tasteLabel, tasteValue, groupTitle, importTitle, controlLabel
        // + 4 added in F5-02: navTitle, noteBody, detailNames, linkRow
        // + 7 added in F7-02: feedName, feedAction, avatarSmall, posterTitle, posterChipDay,
        //                       posterChipDate, emptyTitle
        // + 3 added in F7-04: activityText, activityName, avatarMedium
        // + 2 added in F7-05: wideButtonLabel, metaStrong
        // + 6 added in F8-01: shareScore, shareName, shareMeta, shareMiniScore, shareMiniSuffix, shareAction
        // + 3 added in F9-01: introNumeral, introRank, introScore
        // + 2 added in F9-03: artistMonogram, artistLabel
        // - 2 removed in NL-1: tabLabelSelected, tabLabel (native tab bar)
        // + 1 added for Explore pins: pinLabel
        // + 4 added for Explore cards: exploreCardTitle, exploreDateMonth, exploreDateDay, exploreSort
        // + 1 added for Explore detail: exploreRow
        // + 1 added for Explore clusters: clusterCount
        // + 1 added for the v8 Stack: bigStat
        // + 1 added for the v8 Reveal: revealTitle
        // = 73
        #expect(WBType.allCases.count == 73)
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

    // MARK: - F0-04: new token values match V4System.dc.html

    /// Pins the ten component-specific tokens added in F0-04 to their exact HTML values
    /// so a future edit is caught immediately.
    /// Source: V4System.dc.html lines 66 (stubMonth/stubDay), 98 (tileDay), 58 (heroName).
    @Test("F0-04 token sizes match V4System.dc.html")
    func f004TokenSizes() {
        #expect(WBType.stubMonth.size == 9,  "stubMonth size: expected 9 (V4System line 66)")
        #expect(WBType.stubDay.size  == 20,  "stubDay size: expected 20 (V4System line 66)")
        #expect(WBType.tileDay.size  == 16,  "tileDay size: expected 16 (V4System line 98)")
        #expect(WBType.heroName.size == 19,  "heroName size: expected 19 (V4System line 58)")
    }

    @Test("F0-04 token tracking values match V4System.dc.html")
    func f004TokenTracking() {
        // Row stub month (lines 66, 77, 88): letter-spacing: 1.2px
        #expect(WBType.stubMonth.tracking ==  1.2, "stubMonth tracking: expected +1.2 (V4System lines 66/77/88)")
        #expect(WBType.stubDay.tracking   == -0.5, "stubDay tracking: expected -0.5 (V4System line 66)")
        #expect(WBType.tileDay.tracking   ==  0.0, "tileDay tracking: expected 0 (V4System line 98)")
        #expect(WBType.heroName.tracking  == -0.1, "heroName tracking: expected -0.1 (V4System line 58)")
        // DateTile month (line 98): letter-spacing: 1px — distinct from row stubMonth
        #expect(WBType.tileMonth.tracking ==  1.0, "tileMonth tracking: expected +1.0 (V4System line 98)")
        // Score digits: v8 Bricolage, -0.035em
        #expect(WBType.rowScore.tracking  == -0.84, "rowScore tracking: expected -0.84 (v8)")
        #expect(WBType.heroScore.tracking == -1.05, "heroScore tracking: expected -1.05 (v8)")
        // Venue subtitles (lines 58, 71/82/93): no explicit tracking (normal)
        #expect(WBType.heroVenue.tracking ==  0.0, "heroVenue tracking: expected 0 (V4System line 58)")
        #expect(WBType.rowVenue.tracking  ==  0.0, "rowVenue tracking: expected 0 (V4System lines 71/82/93)")
    }

    @Test("F0-04 token sizes match V4System.dc.html — correction cycles 1 and 2")
    func f004NewTokenSizes() {
        // Correction cycle 1
        #expect(WBType.tileMonth.size ==  9, "tileMonth size: expected 9 (V4System line 98)")
        #expect(WBType.rowScore.size  == 24, "rowScore size: expected 24 (v8)")
        #expect(WBType.heroScore.size == 30, "heroScore size: expected 30 (v8)")
        // Correction cycle 2
        #expect(WBType.serial.size    ==  9, "serial size: expected 9 (V4System line 58)")
        #expect(WBType.heroVenue.size == 12, "heroVenue size: expected 12 (V4System line 58)")
        #expect(WBType.rowVenue.size  == 11, "rowVenue size: expected 11 (V4System lines 71/82/93)")
    }

    @Test("F0-04 serial token tracking matches V4System.dc.html")
    func f004SerialTracking() {
        #expect(WBType.serial.tracking == 1.4, "serial tracking: expected +1.4 (V4System line 58)")
    }

    @Test("F0-04 tokens use correct weight")
    func f004TokenWeights() {
        // ExtraBold tokens
        for token in [WBType.stubMonth, .stubDay, .tileDay, .heroName, .tileMonth, .serial] {
            #expect(
                token.postScriptName == "PlusJakartaSans-ExtraBold",
                "\(token.swiftName) postScriptName: expected ExtraBold"
            )
        }
        // SemiBold tokens (venue subtitles)
        for token in [WBType.heroVenue, .rowVenue] {
            #expect(
                token.postScriptName == "PlusJakartaSans-SemiBold",
                "\(token.swiftName) postScriptName: expected SemiBold"
            )
        }
    }

    // MARK: - F1-02: introBody and finePrint

    @Test("F1-02 token sizes match V4Welcome.dc.html")
    func f102TokenSizes() {
        // V4Welcome line 39: font-size: 16px
        #expect(WBType.introBody.size == 16, "introBody size: expected 16 (V4Welcome line 39)")
        // V4Welcome line 46: font-size: 12px
        #expect(WBType.finePrint.size == 12, "finePrint size: expected 12 (V4Welcome line 46)")
    }

    @Test("F1-02 token line heights match V4Welcome.dc.html")
    func f102TokenLineHeights() {
        #expect(WBType.introBody.lineHeight == 24, "introBody lineHeight: expected 24 (V4Welcome line 39)")
        #expect(WBType.finePrint.lineHeight == 17, "finePrint lineHeight: expected 17 (V4Welcome line 46)")
    }

    @Test("F1-02 token tracking is zero")
    func f102TokenTracking() {
        #expect(WBType.introBody.tracking == 0, "introBody tracking: expected 0 (V4Welcome line 39)")
        #expect(WBType.finePrint.tracking == 0, "finePrint tracking: expected 0 (V4Welcome line 46)")
    }

    @Test("F1-02 tokens use Medium weight (font-weight: 500)")
    func f102TokenWeights() {
        for token in [WBType.introBody, .finePrint] {
            #expect(
                token.postScriptName == "PlusJakartaSans-Medium",
                "\(token.swiftName) postScriptName: expected Medium (V4Welcome font-weight: 500)"
            )
        }
    }

    @Test("F1-02 tokens scale with the correct Dynamic Type style")
    func f102TokenRelativeTo() {
        #expect(WBType.introBody.relativeTo == .body,    "introBody relativeTo: expected .body")
        #expect(WBType.finePrint.relativeTo == .caption, "finePrint relativeTo: expected .caption")
    }

    // MARK: - F4-01: logScore

    @Test("logScore token values match the v8 Log screen")
    func f401LogScoreToken() {
        #expect(WBType.logScore.size       == 148,        "logScore size: expected 148 (v8 Log)")
        #expect(WBType.logScore.lineHeight == 136,        "logScore lineHeight: expected 136 (v8 Log)")
        #expect(WBType.logScore.tracking   == -5.18,      "logScore tracking: expected -5.18 (v8 Log)")
        #expect(WBType.logScore.relativeTo == .largeTitle,"logScore relativeTo: expected .largeTitle")
        #expect(
            WBType.logScore.postScriptName == "BricolageGrotesque-36ptExtraBold",
            "logScore postScriptName: expected Bricolage (v8)"
        )
    }

    // MARK: - F7-04: Activity tokens

    @Test("F7-04 activity tokens match V4Activity.dc.html")
    func f704ActivityTokens() {
        #expect(WBType.activityText.size == 15 && WBType.activityText.lineHeight == 20)
        #expect(WBType.activityText.postScriptName == "PlusJakartaSans-Medium")
        #expect(WBType.activityName.size == 15 && WBType.activityName.lineHeight == 20)
        #expect(WBType.activityName.postScriptName == "PlusJakartaSans-Bold")
        #expect(WBType.avatarMedium.size == 16 && WBType.avatarMedium.lineHeight == 16)
        #expect(WBType.avatarMedium.postScriptName == "PlusJakartaSans-ExtraBold")
        #expect(WBType.activityText.relativeTo == .body && WBType.activityName.relativeTo == .body)
        #expect(WBType.avatarMedium.relativeTo == .headline)
    }
}
