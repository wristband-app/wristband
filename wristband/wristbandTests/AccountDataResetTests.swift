//
//  AccountDataResetTests.swift
//  wristbandTests
//
//  F10-05a: local per-account cleanup after a successful account deletion.
//

import Testing
import Foundation
@testable import wristband

@MainActor
private final class StubQueue: PendingWristbandQueueClearing {
    private(set) var discarded: [UUID] = []
    func discardAll(for userID: UUID) { discarded.append(userID) }
}

@MainActor
@Suite("AccountDataReset")
struct AccountDataResetTests {

    private func isolatedDefaults() -> UserDefaults {
        let name = "AccountDataResetTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test("removes both keys, leaves others, clears the queue and resets the shell")
    func resetsEverything() {
        let defaults = isolatedDefaults()
        defaults.set(["a"], forKey: RecentSearchesStore.defaultsKey)
        defaults.set(true, forKey: ActivityViewModel.bannerDismissedKey)
        defaults.set("keep", forKey: "other")
        let queue = StubQueue()
        let shell = AppShell()
        shell.selectedTab = .profile
        shell.isSearchPresented = true
        shell.isTabBarHidden = true
        let userID = UUID()

        AccountDataReset(defaults: defaults, pendingQueue: queue, shell: shell).run(for: userID)

        #expect(defaults.object(forKey: RecentSearchesStore.defaultsKey) == nil)
        #expect(defaults.object(forKey: ActivityViewModel.bannerDismissedKey) == nil)
        #expect(defaults.string(forKey: "other") == "keep")
        #expect(queue.discarded == [userID])
        #expect(shell.selectedTab == .feed)
        #expect(!shell.isSearchPresented)
        #expect(!shell.isTabBarHidden)
    }

    @Test("nil queue and shell are fine")
    func nilCollaborators() {
        AccountDataReset(defaults: isolatedDefaults()).run(for: UUID())
    }
}
