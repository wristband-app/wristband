//
//  ProfileView.swift
//  wristband
//
//  B13 Profile screen (F5-01). Design: design/v4/screens/V4Profile.dc.html.
//  Replaces the Profile tab placeholder. The root navigation bar is hidden; the settings
//  glyph lives in the scroll content, as in the design.
//
//  Refresh triggers: first appearance, the Profile tab becoming selected, the Search
//  sheet closing while Profile is selected, and pull-to-refresh. Tabs stay mounted, so
//  `.task` alone would never pick up a wristband collected through Search.
//

import SwiftUI

struct ProfileView: View {

    @State private var viewModel: ProfileViewModel
    @State private var showSettings = false

    // Optional so previews that don't inject AppShell still compile.
    @Environment(AppShell.self) private var shell: AppShell?

    init(viewModel: ProfileViewModel? = nil) {
        _viewModel = State(initialValue: viewModel ?? ProfileViewModel())
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                settingsRow
                content
            }
        }
        .contentMargins(.horizontal, Spacing.lg, for: .scrollContent)
        .background(Color.wbPaper)
        .safeAreaInset(edge: .bottom) {
            Color.clear
                .frame(height: FloatingTabBar.height + FloatingTabBar.bottomInset)
        }
        .toolbar(.hidden, for: .navigationBar)
        .refreshable { await viewModel.refresh() }
        .task { await viewModel.load() }
        .onChange(of: shell?.selectedTab) { _, newTab in
            if newTab == .profile { Task { await viewModel.refresh() } }
        }
        .onChange(of: shell?.isSearchPresented) { oldValue, newValue in
            if oldValue == true, newValue == false, shell?.selectedTab == .profile {
                Task { await viewModel.refresh() }
            }
        }
        .sheet(isPresented: $showSettings) { SettingsSheet() }
        // Fire haptic only on false → true (sheet opening). Dismiss produces no haptic.
        .sensoryFeedback(Haptics.sheetOpen(), trigger: showSettings) { _, new in new }
        .wbToast($viewModel.refreshToast)
    }

    // MARK: Settings

    private var settingsRow: some View {
        HStack {
            Spacer()
            Button {
                showSettings = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .imageScale(.large)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(Color.wbInk)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityShowsLargeContentViewer()
            .padding(.trailing, -10) // V4Profile line 22: margin-right -10px, so the glyph meets the margin
            .accessibilityLabel("Settings")
        }
    }

    // MARK: States

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .loading:
            skeleton
        case .failed:
            errorState
        case .loaded:
            if let header = viewModel.header {
                ProfileHeaderView(header: header, followCounts: viewModel.followCounts)
                ProfileStatBand(stats: viewModel.stats)
                    .padding(.top, Spacing.lg)
                if !viewModel.tasteCards.isEmpty {
                    TasteCardsView(cards: viewModel.tasteCards)
                }
                TicketmasterImportRow()
                if viewModel.isEmpty {
                    ProfileEmptyWristbands { shell?.isSearchPresented = true }
                        .padding(.top, 26) // V4Profile line 53: section margin-top 26px
                } else {
                    ProfileWristbandsSection(viewModel: viewModel)
                }
            }
        }
    }

    private var skeleton: some View {
        VStack(alignment: .leading, spacing: 0) {
            ProfileHeaderView(header: .placeholder, followCounts: FollowCounts(followers: 0, following: 0))
            ProfileStatBand(stats: .placeholder)
                .padding(.top, Spacing.lg)
            VStack(spacing: Spacing.xs) {
                ForEach(0..<3, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: Radius.row, style: .continuous)
                        .fill(Color.wbFill)
                        .frame(height: 56) // WristbandView row height
                }
            }
            .padding(.top, Spacing.xl)
        }
        .redacted(reason: .placeholder)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading your profile")
    }

    private var errorState: some View {
        VStack(spacing: Spacing.md) {
            Text("We couldn't load your profile.")
                .wbType(.body)
                .foregroundStyle(Color.wbSecondary)
                .multilineTextAlignment(.center)
            Button("Retry") { Task { await viewModel.retry() } }
                .buttonStyle(.wbFill)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.xxl)
    }
}

// MARK: - Previews

#if DEBUG
private struct ProfilePreview: View {
    var mode: PreviewProfileReader.Mode = .loaded
    var grouping: WristbandGrouping = .year

    var body: some View {
        let model = ProfileViewModel(
            reader: PreviewProfileReader(mode: mode),
            calendar: Calendar(identifier: .gregorian)
        )
        NavigationStack { ProfileView(viewModel: model) }
            .task {
                await model.load()
                model.grouping = grouping
            }
            .environment(AppShell())
            .environment(AuthStore(client: nil))
            .environment(AppRouter())
    }
}

#Preview("Profile · loaded, Year") { ProfilePreview() }
#Preview("Profile · Venue") { ProfilePreview(grouping: .venue) }
#Preview("Profile · Score") { ProfilePreview(grouping: .score) }
#Preview("Profile · empty") { ProfilePreview(mode: .empty) }
#Preview("Profile · loading") { ProfilePreview(mode: .loading) }
#Preview("Profile · error") { ProfilePreview(mode: .failing) }
#Preview("Profile · AX5") {
    ProfilePreview().environment(\.dynamicTypeSize, .accessibility5)
}
#Preview("Profile · Reduce Motion") {
    ProfilePreview().environment(\.wbReduceMotion, true)
}
#endif
