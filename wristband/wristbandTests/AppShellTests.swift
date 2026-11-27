//
//  AppShellTests.swift
//  wristbandTests
//
//  Pins the native tab shell: tab order, titles and SF Symbol names.
//

import Testing
@testable import wristband

@MainActor
@Suite("App shell")
struct AppShellTests {

    @Test("AppTab.allCases order is feed, explore, myShows, profile")
    func tabOrder() {
        #expect(AppTab.allCases == [.feed, .explore, .myShows, .profile])
    }

    @Test("AppTab titles")
    func titles() {
        #expect(AppTab.feed.title == "Feed")
        #expect(AppTab.explore.title == "Explore")
        #expect(AppTab.myShows.title == "My Shows")
        #expect(AppTab.profile.title == "Profile")
    }

    @Test("AppTab SF Symbol names")
    func symbols() {
        #expect(AppTab.feed.systemImage == "safari")
        #expect(AppTab.explore.systemImage == "map")
        #expect(AppTab.myShows.systemImage == "music.note.list")
        #expect(AppTab.profile.systemImage == "person")
    }
}
