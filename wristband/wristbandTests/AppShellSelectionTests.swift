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

    @Test("selecting Stack switches tab without opening the sheet")
    func selectStackSwitches() {
        let shell = AppShell()
        shell.selectedTab = .stack
        #expect(shell.selectedTab == .stack)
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
        shell.selectedTab = .stack
        shell.isSearchPresented = true
        shell.selectedTab = .feed
        #expect(shell.selectedTab == .feed)
        #expect(shell.isSearchPresented)
    }

    @Test("the + opens the sheet and keeps the current tab; a real tab switches")
    func selectLogOpensSheet() {
        let shell = AppShell()
        shell.select(.stack)
        #expect(shell.selectedTab == .stack && !shell.isSearchPresented)
        shell.select(.log)
        #expect(shell.selectedTab == .stack && shell.isSearchPresented)
    }

    @Test("resetForNewSession returns to Feed and closes the sheet")
    func resetForNewSession() {
        let shell = AppShell()
        shell.selectedTab = .stack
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

    @Test("setting selectedTab to .stack propagates")
    func selectedTabWriteProfiles() {
        let shell = AppShell()
        shell.selectedTab = .stack
        #expect(shell.selectedTab == .stack)
    }

    @Test("setting isSearchPresented to true propagates")
    func isSearchPresentedWriteTrue() {
        let shell = AppShell()
        shell.isSearchPresented = true
        #expect(shell.isSearchPresented == true)
    }
}
