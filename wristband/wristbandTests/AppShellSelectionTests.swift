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
        #expect(AppShell().selectedTab == .feed)
    }

    @Test("selecting Profile switches tab without opening the sheet")
    func selectProfileSwitches() {
        let shell = AppShell()
        shell.selectedTab = .profile
        #expect(shell.selectedTab == .profile)
        #expect(!shell.isSearchPresented)
    }

    @Test("selecting Explore switches tab without opening the sheet")
    func selectExploreSwitches() {
        let shell = AppShell()
        shell.selectedTab = .explore
        #expect(shell.selectedTab == .explore)
        #expect(!shell.isSearchPresented)
    }

    @Test("selecting Feed returns to Feed and leaves the sheet flag alone")
    func selectFeedLeavesSheet() {
        let shell = AppShell()
        shell.selectedTab = .profile
        shell.isSearchPresented = true
        shell.selectedTab = .feed
        #expect(shell.selectedTab == .feed)
        #expect(shell.isSearchPresented)
    }

    @Test("resetForNewSession returns to Feed and closes the sheet")
    func resetForNewSession() {
        let shell = AppShell()
        shell.selectedTab = .profile
        shell.isSearchPresented = true
        shell.resetForNewSession()
        #expect(shell.selectedTab == .feed)
        #expect(!shell.isSearchPresented)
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
