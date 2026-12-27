//
//  RootView.swift
//  wristband
//
//  App shell: the native TabView (Liquid Glass bar) with Feed, Explore and Stack, each owning a
//  NavigationStack so push paths survive tab switches, plus a separate orange + that opens the
//  Search sheet (design/v8).
//
//  RootView owns the FriendsStore (F7-01) and injects it app-wide; it is recreated per
//  shell session, so sign-out drops the previous user's follow graph.
//

import SwiftUI

// MARK: - RootView

struct RootView: View {

    @Environment(AppShell.self) private var shell
    @State private var friends = FriendsStore()

    /// Tab bars recolour symbols, so the orange has to be baked into the image.
    private static let logIcon: UIImage = {
        let size = UIImage.SymbolConfiguration(pointSize: 46, weight: .bold)
        let colors = UIImage.SymbolConfiguration(paletteColors: [.white, UIColor(Color.wbOrange)])
        return (UIImage(systemName: "plus.circle.fill", withConfiguration: size.applying(colors)) ?? UIImage())
            .withRenderingMode(.alwaysOriginal)
    }()

    var body: some View {
        @Bindable var shell = shell
        TabView(selection: $shell.selectedTab) {
            Tab(AppTab.feed.title, systemImage: AppTab.feed.systemImage, value: AppTab.feed) {
                NavigationStack { FeedView() }
            }
            Tab(AppTab.explore.title, systemImage: AppTab.explore.systemImage, value: AppTab.explore) {
                NavigationStack { ExploreView() }
            }
            Tab(AppTab.stack.title, systemImage: AppTab.stack.systemImage, value: AppTab.stack) {
                NavigationStack { StackView() }
            }
            // The search role is what sets a tab apart as its own round button. AppShell turns
            // the selection into the Search sheet, so this tab never shows content.
            Tab(value: AppTab.log, role: .search) {
                Color.wbPaper
            } label: {
                Label {
                    Text(AppTab.log.title)
                } icon: {
                    Image(uiImage: Self.logIcon)
                }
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
