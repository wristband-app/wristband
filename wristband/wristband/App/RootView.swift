//
//  RootView.swift
//  wristband
//
//  App shell: the native TabView (Liquid Glass bar) with four tabs, Feed, Explore, My Shows and
//  Profile, each owning a NavigationStack so push paths survive tab switches. The Search sheet
//  opens from in-screen entry points (search bar, empty states), not from the tab bar (#144).
//
//  RootView owns the FriendsStore (F7-01) and injects it app-wide; it is recreated per
//  shell session, so sign-out drops the previous user's follow graph.
//

import SwiftUI

// MARK: - RootView

struct RootView: View {

    @Environment(AppShell.self) private var shell
    @State private var friends = FriendsStore()

    var body: some View {
        @Bindable var shell = shell
        TabView(selection: $shell.selectedTab) {
            Tab(AppTab.feed.title, systemImage: AppTab.feed.systemImage, value: AppTab.feed) {
                NavigationStack { FeedView() }
            }
            Tab(AppTab.explore.title, systemImage: AppTab.explore.systemImage, value: AppTab.explore) {
                NavigationStack { ExploreView() }
            }
            Tab(AppTab.myShows.title, systemImage: AppTab.myShows.systemImage, value: AppTab.myShows) {
                NavigationStack { LineupView() }
            }
            Tab(AppTab.profile.title, systemImage: AppTab.profile.systemImage, value: AppTab.profile) {
                NavigationStack { ProfileView() }
            }
        }
        // No minimize-on-scroll: the bar stays full size while scrolling (#144).
        .tint(Color.wbInk)
        .sheet(isPresented: $shell.isSearchPresented) {
            SearchStartView()
        }
        // Fire haptic only on false → true (sheet opening). Dismiss produces no haptic.
        .sensoryFeedback(Haptics.sheetOpen(), trigger: shell.isSearchPresented) { _, new in new }
        .environment(friends)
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
