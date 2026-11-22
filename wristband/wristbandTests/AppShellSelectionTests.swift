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

    @Test("selectedTab defaults to .discover")
    func selectedTabDefaultIsDiscover() {
        #expect(AppShell().selectedTab == .discover)
    }

    @Test("select(.log) opens the sheet and leaves the tab alone")
    func selectLogOpensSheet() {
        let shell = AppShell()
        shell.select(.myShows)
        shell.select(.log)
        #expect(shell.isSearchPresented)
        #expect(shell.selectedTab == .myShows)
    }

    @Test("select(.profile) switches tab without opening the sheet")
    func selectProfileSwitches() {
        let shell = AppShell()
        shell.select(.profile)
        #expect(shell.selectedTab == .profile)
        #expect(!shell.isSearchPresented)
    }

    @Test("select(.explore) switches tab without opening the sheet")
    func selectExploreSwitches() {
        let shell = AppShell()
        shell.select(.explore)
        #expect(shell.selectedTab == .explore)
        #expect(!shell.isSearchPresented)
    }

    @Test("select(.log) from the default tab never stores .log")
    func selectLogNeverStored() {
        let shell = AppShell()
        shell.select(.log)
        shell.select(.log)
        #expect(shell.selectedTab == .discover)
        #expect(shell.isSearchPresented)
    }

    @Test("select(.discover) returns to Discover and leaves the sheet flag alone")
    func selectDiscoverLeavesSheet() {
        let shell = AppShell()
        shell.select(.profile)
        shell.isSearchPresented = true
        shell.select(.discover)
        #expect(shell.selectedTab == .discover)
        #expect(shell.isSearchPresented)
    }

    @Test("resetForNewSession returns to Discover and closes the sheet")
    func resetForNewSession() {
        let shell = AppShell()
        shell.select(.profile)
        shell.isSearchPresented = true
        shell.resetForNewSession()
        #expect(shell.selectedTab == .discover)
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
