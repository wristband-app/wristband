//
//  AppShell.swift
//  wristband
//
//  Observable shell state shared between RootView and child views that need
//  to control tab selection or the Search sheet (F4-03).
//
//  Kept separate from AppRouter so the top-level route decision (splash / welcome /
//  username / shell) is unaffected. AppShell owns only what is inside the shell:
//  which tab is active and whether the Search sheet is open.
//

import Observation

// MARK: - AppShell

/// Observable container for in-shell navigation state.
///
/// Instantiated in `wristbandApp` and injected via `.environment(appShell)`.
/// `RootView` reads it via `@Environment(AppShell.self)` and writes through `@Bindable`.
/// `EventDetailView` reads it to implement the Reveal Done action (F4-03).
@MainActor
@Observable
final class AppShell {

    /// The currently visible tab. Never `.log`.
    var selectedTab: AppTab = .feed

    /// Whether the Search sheet (SearchStartView), where shows are found and logged, is presented.
    var isSearchPresented: Bool = false

    /// A new shell session starts on Feed with the sheet closed. AppRootView calls this when the route leaves the shell.
    func resetForNewSession() {
        selectedTab = .feed
        isSearchPresented = false
    }

    /// The + is an action, not a destination: it opens the sheet and leaves the tab alone.
    func select(_ tab: AppTab) {
        if tab == .log { isSearchPresented = true } else { selectedTab = tab }
    }
}
