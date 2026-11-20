//
//  RootView.swift
//  wristband
//
//  App shell: three permanent NavigationStacks with a floating pill tab bar
//  and an orange (+) search button overlay.
//
//  Architecture: all three NavigationStacks are mounted in a ZStack at all times.
//  Inactive tabs use `.opacity(0).allowsHitTesting(false).accessibilityHidden(true)`
//  so navigation paths are preserved across tab switches.
//
//  RootView owns the FriendsStore (F7-01) and injects it app-wide; it is recreated per
//  shell session, so sign-out drops the previous user's follow graph.
//
//  Overlay insets from V4Home.dc.html line 122: left/right 16pt, bottom 26pt, gap 10pt.
//

import SwiftUI

// MARK: - RootView

/// Root container for the app shell.
///
/// Reads tab selection and search sheet state from `AppShell` (injected by `wristbandApp`).
/// All three tab `NavigationStack`s remain mounted behind the active one so push
/// paths survive tab switches (see Edge Cases in F0-06 spec).
struct RootView: View {

    @Environment(AppShell.self) private var shell
    @State private var friends = FriendsStore()

    var body: some View {
        @Bindable var shell = shell
        ZStack(alignment: .bottom) {
            // Three NavigationStacks — always mounted, toggled via opacity.
            ForEach(AppTab.allCases) { tab in
                tabStack(for: tab)
                    .opacity(shell.selectedTab == tab ? 1 : 0)
                    .allowsHitTesting(shell.selectedTab == tab)
                    .accessibilityHidden(shell.selectedTab != tab)
            }

            // Floating overlay: pill tab bar + orange (+) button.
            HStack(spacing: FloatingTabBar.searchButtonGap) {
                FloatingTabBar(selection: $shell.selectedTab)
                SearchButton {
                    shell.isSearchPresented = true
                }
            }
            .padding(.horizontal, FloatingTabBar.sideInset)
            .padding(.bottom, FloatingTabBar.bottomInset)
            // Prevent the overlay from travelling with the keyboard when a sheet presents.
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .opacity(shell.isTabBarHidden ? 0 : 1)
            .allowsHitTesting(!shell.isTabBarHidden)
            .accessibilityHidden(shell.isTabBarHidden)
            .wbAnimation(Motion.standard, value: shell.isTabBarHidden)
        }
        .sheet(isPresented: $shell.isSearchPresented) {
            SearchStartView()
        }
        // Fire haptic only on false → true (sheet opening). Dismiss produces no haptic.
        .sensoryFeedback(Haptics.sheetOpen(), trigger: shell.isSearchPresented) { _, new in new }
        .environment(friends)
    }

    // MARK: - Private

    @ViewBuilder
    private func tabStack(for tab: AppTab) -> some View {
        switch tab {
        case .feed:
            NavigationStack {
                FeedPlaceholderView()
            }
        case .lineup:
            NavigationStack {
                LineupView()
            }
        case .profile:
            NavigationStack {
                ProfileView()
            }
        }
    }
}

// MARK: - Previews

#Preview("RootView") {
    RootView()
        .environment(AppShell())
}

#Preview("RootView · AX5") {
    RootView()
        .environment(AppShell())
        .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("RootView · Reduce Transparency") {
    RootView()
        .environment(AppShell())
        .environment(\.wbReduceTransparency, true)
}
