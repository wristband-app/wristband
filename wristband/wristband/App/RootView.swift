//
//  RootView.swift
//  wristband
//
//  App shell: a TabView with Feed, Explore and Stack, each owning a NavigationStack so push
//  paths survive tab switches. The system bar is hidden; `FloatingTabBar` draws the design/v8
//  bar and the orange + that opens the Search sheet.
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
                NavigationStack { FeedView().floatingTabBar() }
            }
            Tab(AppTab.explore.title, systemImage: AppTab.explore.systemImage, value: AppTab.explore) {
                NavigationStack { ExploreView() }
            }
            Tab(AppTab.stack.title, systemImage: AppTab.stack.systemImage, value: AppTab.stack) {
                NavigationStack { StackView().floatingTabBar() }
            }
        }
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
