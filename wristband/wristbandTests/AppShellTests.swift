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

    @Test("AppTab.allCases order is discover, explore, myShows, profile, log")
    func tabOrder() {
        #expect(AppTab.allCases == [.discover, .explore, .myShows, .profile, .log])
    }

    @Test("AppTab titles")
    func titles() {
        #expect(AppTab.discover.title == "Discover")
        #expect(AppTab.explore.title == "Explore")
        #expect(AppTab.myShows.title == "My Shows")
        #expect(AppTab.profile.title == "Profile")
        #expect(AppTab.log.title == "Log a show")
    }

    @Test("AppTab SF Symbol names")
    func symbols() {
        #expect(AppTab.discover.systemImage == "safari")
        #expect(AppTab.explore.systemImage == "map")
        #expect(AppTab.myShows.systemImage == "music.note.list")
        #expect(AppTab.profile.systemImage == "person")
        #expect(AppTab.log.systemImage == "plus")
    }
}
