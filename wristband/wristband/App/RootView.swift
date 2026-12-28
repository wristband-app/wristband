//
//  RootView.swift
//  wristband
//
//  App shell: the native TabView (Liquid Glass bar) with Feed, Explore and Stack, each owning a
//  NavigationStack so push paths survive tab switches. The separate + is a tab the system draws
//  apart; the selection binding intercepts it and opens the Search sheet instead.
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
            Tab(AppTab.feed.title, systemImage: AppTab.feed.systemImage, value: AppTab.feed) {
                NavigationStack { FeedView() }
            }
            Tab(AppTab.explore.title, systemImage: AppTab.explore.systemImage, value: AppTab.explore) {
                NavigationStack { ExploreView() }
            }
            Tab(AppTab.stack.title, systemImage: AppTab.stack.systemImage, value: AppTab.stack) {
                NavigationStack { StackView() }
            }
            // Never shown: selecting it opens the sheet.
            Tab(AppTab.log.title, systemImage: AppTab.log.systemImage, value: AppTab.log, role: .separate) {
                Color.wbPaper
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

private extension TabRole {
    /// The role drawn as its own circle beside the bar. The iOS 27 SDK moved that from search to
    /// prominent (#144). CI builds with Xcode 26.4, which has no `.prominent`.
    static var separate: TabRole {
        #if compiler(>=6.4)
        if #available(iOS 27, *) { return .prominent }
        #endif
        return .search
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
