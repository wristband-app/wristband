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

    /// The currently visible tab in the floating pill bar.
    var selectedTab: AppTab = .feed

    /// Whether the Search sheet (the full-screen SearchStartView) is currently presented.
    var isSearchPresented: Bool = false

    /// True while a full-width bottom bar owns the screen (Wristband detail, F5-02), so the
    /// floating tab bar and search button step aside.
    var isTabBarHidden: Bool = false
}
