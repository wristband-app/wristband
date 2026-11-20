//
//  AppShellTests.swift
//  wristbandTests
//
//  Swift Testing suite for F0-06 app-shell-tabs acceptance criteria.
//  Spec: .pipeline/f0-app-shell-tabs/spec.md
//
//  Pins: tab order, labels, SF Symbol names, FloatingTabBar geometry and shadow constants,
//  SearchButton geometry and shadow constants, accessibility label, and tab label tokens.
//  Every #expect cites the V4Home.dc.html line it enforces.
//

import Testing
import SwiftUI
@testable import wristband

// MARK: - Suite

@MainActor
@Suite("App shell")
struct AppShellTests {

    // MARK: - AppTab order

    /// Tab order must be feed, lineup, profile — left-to-right in the pill bar.
    /// Source: V4Home.dc.html line 124 anchor order.
    @Test("AppTab.allCases order is feed, lineup, profile")
    func tabOrder() {
        #expect(AppTab.allCases == [.feed, .lineup, .profile],
                "Tab order: expected [.feed, .lineup, .profile] (V4Home line 124)")
    }

    /// F5-02: the tab bar is only hidden while a detail screen asks for it.
    @Test("AppShell.isTabBarHidden defaults to false")
    func tabBarVisibleByDefault() {
        #expect(AppShell().isTabBarHidden == false)
    }

    // MARK: - AppTab titles

    @Test("AppTab titles match V4Home line 124")
    func tabTitles() {
        #expect(AppTab.feed.title    == "Feed",    "feed title: expected \"Feed\" (V4Home line 124)")
        #expect(AppTab.lineup.title  == "Lineup",  "lineup title: expected \"Lineup\" (V4Home line 124)")
        #expect(AppTab.profile.title == "Profile", "profile title: expected \"Profile\" (V4Home line 124)")
    }

    // MARK: - AppTab SF Symbol names

    @Test("AppTab.feed SF Symbol names match V4Home line 124")
    func feedSymbols() {
        #expect(AppTab.feed.symbolSelected   == "house.fill", "feed.symbolSelected (V4Home line 124)")
        #expect(AppTab.feed.symbolUnselected == "house",      "feed.symbolUnselected (V4Home line 124)")
    }

    @Test("AppTab.lineup SF Symbol names match V4Home line 124")
    func lineupSymbols() {
        // list.number has no fill variant; weight swap used for selected state.
        #expect(AppTab.lineup.symbolSelected   == "list.number", "lineup.symbolSelected (V4Home line 124)")
        #expect(AppTab.lineup.symbolUnselected == "list.number", "lineup.symbolUnselected (V4Home line 124)")
    }

    @Test("AppTab.profile SF Symbol names match V4Home line 124")
    func profileSymbols() {
        #expect(AppTab.profile.symbolSelected   == "person.fill", "profile.symbolSelected (V4Home line 124)")
        #expect(AppTab.profile.symbolUnselected == "person",      "profile.symbolUnselected (V4Home line 124)")
    }

    // MARK: - FloatingTabBar geometry constants

    @Test("FloatingTabBar geometry constants match V4Home line 123")
    func tabBarGeometry() {
        #expect(FloatingTabBar.height        == 64,   "height: expected 64 (V4Home line 123)")
        #expect(FloatingTabBar.cornerRadius  == 32,   "cornerRadius: expected 32 (V4Home line 123)")
        #expect(FloatingTabBar.innerPadding  == 6,    "innerPadding: expected 6 (V4Home line 123)")
        #expect(FloatingTabBar.itemGap       == 2,    "itemGap: expected 2 (V4Home line 123)")
    }

    @Test("FloatingTabBar tab item constants match V4Home line 124")
    func tabItemGeometry() {
        #expect(FloatingTabBar.itemHeight           == 52,   "itemHeight: expected 52 (V4Home line 124)")
        #expect(FloatingTabBar.itemCornerRadius     == 26,   "itemCornerRadius: expected 26 (V4Home line 124)")
        #expect(FloatingTabBar.selectedBackgroundOpacity == 0.07,
                "selectedBackgroundOpacity: expected 0.07 (V4Home line 124)")
    }

    // MARK: - FloatingTabBar shadow constants

    @Test("FloatingTabBar shadow constants match V4Home line 123")
    func tabBarShadow() {
        // Ring: 0 0 0 1px rgba(20,20,24,0.06)
        #expect(FloatingTabBar.ringStrokeOpacity == 0.06,
                "ringStrokeOpacity: expected 0.06 (V4Home line 123)")
        // Drop shadow: 0 12px 28px rgba(20,20,24,0.12); CSS blur 28 ÷ 2 = SwiftUI radius 14
        #expect(FloatingTabBar.shadowOpacity  == 0.12,
                "shadowOpacity: expected 0.12 (V4Home line 123)")
        #expect(FloatingTabBar.shadowRadius   == 14,
                "shadowRadius: expected 14 (CSS 28÷2, V4Home line 123)")
        #expect(FloatingTabBar.shadowOffsetY  == 12,
                "shadowOffsetY: expected 12 (V4Home line 123)")
    }

    // MARK: - FloatingTabBar layout insets

    @Test("FloatingTabBar layout insets match V4Home line 122")
    func tabBarInsets() {
        #expect(FloatingTabBar.sideInset        == 16,  "sideInset: expected 16 (V4Home line 122)")
        #expect(FloatingTabBar.bottomInset      == 26,  "bottomInset: expected 26 (V4Home line 122)")
        #expect(FloatingTabBar.searchButtonGap  == 10,  "searchButtonGap: expected 10 (V4Home line 122)")
    }

    // MARK: - SearchButton constants

    @Test("SearchButton constants match V4Home line 126")
    func searchButtonConstants() {
        #expect(SearchButton.diameter     == 64,   "diameter: expected 64 (V4Home line 126)")
        #expect(SearchButton.iconSize     == 28,   "iconSize: expected 28 (V4Home line 126)")
        #expect(SearchButton.shadowOpacity  == 0.32,
                "shadowOpacity: expected 0.32 (V4Home line 126)")
        // CSS blur 28px ÷ 2 = SwiftUI radius 14
        #expect(SearchButton.shadowRadius   == 14,
                "shadowRadius: expected 14 (CSS 28÷2, V4Home line 126)")
        #expect(SearchButton.shadowOffsetY  == 12,
                "shadowOffsetY: expected 12 (V4Home line 126)")
    }

    // MARK: - SearchButton accessibility label

    @Test("SearchButton.accessibilityLabel is \"Search events\"")
    func searchButtonAccessibilityLabel() {
        // Compile-time constant; test pins the value so a copy-edit is immediately caught.
        #expect(SearchButton.accessibilityLabel == "Search events",
                "accessibilityLabel: expected \"Search events\" (F0-06 ticket requirement)")
    }

    // MARK: - Tab label type tokens

    @Test("WBType.tabLabelSelected values match V4Home line 124 (font-weight: 800)")
    func tabLabelSelectedToken() {
        #expect(WBType.tabLabelSelected.size    == 11,
                "tabLabelSelected size: expected 11 (V4Home line 124)")
        #expect(WBType.tabLabelSelected.tracking == 0,
                "tabLabelSelected tracking: expected 0 (V4Home line 124)")
        #expect(WBType.tabLabelSelected.postScriptName == "PlusJakartaSans-ExtraBold",
                "tabLabelSelected postScriptName: expected ExtraBold (font-weight: 800)")
        #expect(WBType.tabLabelSelected.relativeTo == Font.TextStyle.caption2,
                "tabLabelSelected relativeTo: expected .caption2 (11pt, same as .overline)")
    }

    @Test("WBType.tabLabel values match V4Home line 124 (font-weight: 600)")
    func tabLabelToken() {
        #expect(WBType.tabLabel.size    == 11,
                "tabLabel size: expected 11 (V4Home line 124)")
        #expect(WBType.tabLabel.tracking == 0,
                "tabLabel tracking: expected 0 (V4Home line 124)")
        #expect(WBType.tabLabel.postScriptName == "PlusJakartaSans-SemiBold",
                "tabLabel postScriptName: expected SemiBold (font-weight: 600)")
        #expect(WBType.tabLabel.relativeTo == Font.TextStyle.caption2,
                "tabLabel relativeTo: expected .caption2 (11pt, same as .overline)")
    }

    // MARK: - AX5 render smoke test

    /// Confirms RootView renders at AX5 without crashing.
    /// Pattern from TypographyTests.bodyScalesUp.
    @Test("RootView renders at AX5 without crashing")
    func rootViewRendersAtAX5() throws {
        let renderer = ImageRenderer(
            content: RootView()
                .environment(AppShell())  // F4-03: AppShell required after RootView was updated
                .environment(\.dynamicTypeSize, .accessibility5)
        )
        renderer.proposedSize = ProposedViewSize(width: 390, height: 844)
        let image = try #require(renderer.uiImage, "RootView did not render at AX5")
        #expect(image.size.width > 0)
    }
}
