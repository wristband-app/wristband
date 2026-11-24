//
//  RootView.swift
//  wristband
//
//  App shell: the native iOS 26 TabView (Liquid Glass bar) with four tabs, each owning a
//  NavigationStack so push paths survive tab switches. The `+` ("Log a show") is the system
//  search-role slot; the selection binding intercepts it and opens the sheet instead.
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
        TabView(selection: Binding(get: { shell.selectedTab }, set: { shell.select($0) })) {
            Tab(AppTab.discover.title, systemImage: AppTab.discover.systemImage, value: AppTab.discover) {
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
            // Never shown: selecting it opens the sheet. Paper so any flash is plain Paper.
            Tab(value: AppTab.log, role: .search) {
                Color.wbPaper
            } label: {
                Label(AppTab.log.title, systemImage: AppTab.log.systemImage)
            }
        }
        // No minimize-on-scroll: the bar stays full size and `+` stays a separate circle (#144).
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
