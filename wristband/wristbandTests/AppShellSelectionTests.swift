//
//  AppShellSelectionTests.swift
//  wristbandTests
//
//  The + opens the log sheet over the current tab, and a new session resets the shell.
//

import Testing
@testable import wristband

// MARK: - Suite

@MainActor
@Suite("AppShell selection")
struct AppShellSelectionTests {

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
}
