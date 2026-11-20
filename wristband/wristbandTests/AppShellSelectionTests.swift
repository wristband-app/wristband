//
//  AppShellSelectionTests.swift
//  wristbandTests
//
//  Swift Testing suite for the AppShell observable class (F4-03).
//  AppShell is a small value container; these tests pin its defaults and verify
//  that simple writes propagate (the @Observable contract).
//

import Testing
@testable import wristband

// MARK: - Suite

@MainActor
@Suite("AppShell selection")
struct AppShellSelectionTests {

    @Test("selectedTab defaults to .feed")
    func selectedTabDefaultIsFeed() {
        let shell = AppShell()
        #expect(shell.selectedTab == .feed, "selectedTab must default to .feed (F4-03 architecture)")
    }

    @Test("isSearchPresented defaults to false")
    func isSearchPresentedDefaultIsFalse() {
        let shell = AppShell()
        #expect(shell.isSearchPresented == false, "isSearchPresented must default to false (F4-03 architecture)")
    }

    @Test("setting selectedTab to .profile propagates")
    func selectedTabWriteProfiles() {
        let shell = AppShell()
        shell.selectedTab = .profile
        #expect(shell.selectedTab == .profile)
    }

    @Test("setting isSearchPresented to true propagates")
    func isSearchPresentedWriteTrue() {
        let shell = AppShell()
        shell.isSearchPresented = true
        #expect(shell.isSearchPresented == true)
    }
}
