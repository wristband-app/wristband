//
//  ProfileView.swift
//  wristband
//
//  B13 Profile screen (F5-01). Design: design/v4/screens/V4Profile.dc.html.
//  Replaces the Profile tab placeholder. Settings is a trailing glass button in the
//  native navigation bar.
//
//  F5-02: tapping a wristband pushes WristbandDetailView (zoom from the band); the detail
//  hides the native tab bar while it is on screen.
//
//  Refresh triggers: first appearance, the Profile tab becoming selected, the Search
//  sheet closing while Profile is selected, and pull-to-refresh. The tab view keeps
//  tabs alive, so `.task` alone would never pick up a wristband collected through Search.
//

import SwiftUI
import UIKit

struct ProfileView: View {

    @State private var viewModel: ProfileViewModel
    @State private var showSettings = false
    @State private var selectedWristband: ProfileWristband?
    @State private var connectionsTab: ProfileConnectionsTab?
    @Namespace private var wristbandZoom

    // Optional so previews that don't inject AppShell still compile.
    @Environment(AppShell.self) private var shell: AppShell?
    @Environment(PendingWristbandWritesStore.self) private var pendingStore: PendingWristbandWritesStore?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride

    private var reduceMotion: Bool { systemReduceMotion || reduceMotionOverride }

    init(viewModel: ProfileViewModel? = nil) {
        _viewModel = State(initialValue: viewModel ?? ProfileViewModel())
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                content
            }
        }
        .contentMargins(.horizontal, Spacing.lg, for: .scrollContent)
        // F5-02: zoom from the tapped band; a standard push under Reduce Motion.
        .navigationDestination(item: $selectedWristband) { item in
            if reduceMotion {
                detail(for: item)
            } else {
                detail(for: item)
                    .navigationTransition(.zoom(sourceID: item.id, in: wristbandZoom))
            }
        }
        .onChange(of: selectedWristband != nil) { _, isShown in
            if isShown { commitPendingRemoval() }
        }
        .navigationDestination(item: $connectionsTab) { tab in
            ProfileConnectionsView(userID: viewModel.header?.userID, initialTab: tab)
        }
        .onChange(of: connectionsTab) { oldValue, newValue in
            if newValue != nil { commitPendingRemoval() }
            if oldValue != nil, newValue == nil { Task { await viewModel.refresh() } }
        }
        .background(Color.wbPaper)
        .wbToast($viewModel.toast)
        .toolbar {
            if viewModel.state == .loaded, !viewModel.isEmpty, let shell {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Log a show", systemImage: "plus") { shell.isSearchPresented = true }
                        .accessibilityHint("Opens event search")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Settings", systemImage: "gearshape") { showSettings = true }
            }
        }
        .refreshable { await viewModel.refresh() }
        .task {
            viewModel.pendingWrites = pendingStore
            viewModel.backgroundActivity = Self.runInBackground
            await viewModel.load()
        }
        .onChange(of: voiceOverEnabled, initial: true) { _, enabled in
            viewModel.isVoiceOverRunning = enabled
        }
        .onChange(of: shell?.selectedTab) { _, newTab in
            if newTab == .profile { Task { await viewModel.refresh() } }
        }
        .onChange(of: shell?.isSearchPresented) { oldValue, newValue in
            if oldValue == true, newValue == false, shell?.selectedTab == .profile {
                Task { await viewModel.refresh() }
            }
            if newValue == true { commitPendingRemoval() }
        }
        .onDisappear { commitPendingRemoval() }
        .onChange(of: showSettings) { _, isShowing in
            if isShowing { commitPendingRemoval() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { commitPendingRemoval() }
        }
        .sheet(isPresented: $showSettings) { SettingsSheet(wristbandCount: viewModel.state == .loaded ? viewModel.wristbands.count : nil) }
        // Fire haptic only on false → true (sheet opening). Dismiss produces no haptic.
        .sensoryFeedback(Haptics.sheetOpen(), trigger: showSettings) { _, new in new }
        // On the screen, not the row: the row (or the whole section) leaves the tree in the same update.
        .sensoryFeedback(Haptics.delete(), trigger: viewModel.removalCount)
    }

    /// Runs `work` under a background-task assertion so a DELETE can finish after backgrounding.
    private static func runInBackground(_ name: String, _ work: () async -> Void) async {
        var identifier = UIBackgroundTaskIdentifier.invalid
        func end() {
            guard identifier != .invalid else { return }
            UIApplication.shared.endBackgroundTask(identifier)
            identifier = .invalid
        }
        identifier = UIApplication.shared.beginBackgroundTask(withName: name) { end() }
        await work()
        end()
    }

    private func detail(for item: ProfileWristband) -> some View {
        WristbandDetailView(
            item: item,
            collection: viewModel.wristbands,
            onUpdate: { viewModel.applyEdit($0) },
            onDelete: { selectedWristband = nil; viewModel.remove(item.id) }
        )
    }

    /// Ends the Undo window early (Search, Settings, another tab) so the server agrees with the screen.
    private func commitPendingRemoval() {
        Task { await viewModel.commitPendingRemoval() }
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
                ProfileHeaderView(
                    header: header,
                    followCounts: viewModel.followCounts,
                    onTapFollowers: { connectionsTab = .followers },
                    onTapFollowing: { connectionsTab = .following }
                )
                ProfileStatBand(stats: viewModel.stats, onTapArtists: { connectionsTab = .artists })
                    .padding(.top, Spacing.lg)
                if !viewModel.tasteCards.isEmpty {
                    TasteCardsView(cards: viewModel.tasteCards)
                }
                TicketmasterImportRow()
                if viewModel.isEmpty {
                    ProfileEmptyWristbands { shell?.isSearchPresented = true }
                        .padding(.top, 26) // V4Profile line 53: section margin-top 26px
                } else {
                    ProfileWristbandsSection(viewModel: viewModel, zoomNamespace: wristbandZoom) { selectedWristband = $0 }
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
    var deleteFails = false
    var removesFirst = false

    var body: some View {
        let model = ProfileViewModel(
            reader: PreviewProfileReader(mode: mode),
            deleter: PreviewWristbandDeleter(fails: deleteFails),
            undoWindow: removesFirst ? .seconds(1) : .seconds(5),
            calendar: Calendar(identifier: .gregorian)
        )
        NavigationStack { ProfileView(viewModel: model) }
            .task {
                await model.load()
                model.grouping = grouping
                if removesFirst, let first = model.wristbands.first { model.remove(first.id) }
            }
            .environment(AppShell())
            .environment(AuthStore(client: nil))
            .environment(AppRouter())
    }
}

#Preview("Profile · loaded, Year") { ProfilePreview() }
#Preview("Profile · Venue") { ProfilePreview(grouping: .venue) }
#Preview("Profile · Score") { ProfilePreview(grouping: .score) }
#Preview("Profile · delete fails") { ProfilePreview(deleteFails: true, removesFirst: true) }
#Preview("Profile · empty") { ProfilePreview(mode: .empty) }
#Preview("Profile · loading") { ProfilePreview(mode: .loading) }
#Preview("Profile · error") { ProfilePreview(mode: .failing) }
#Preview("Profile · compact, XXXL") {
    ProfilePreview(grouping: .venue)
        .environment(\.dynamicTypeSize, .xxxLarge)
        .frame(width: 320)
}
#Preview("Profile · AX5") {
    ProfilePreview().environment(\.dynamicTypeSize, .accessibility5)
}
#Preview("Profile · Reduce Motion") {
    ProfilePreview().environment(\.wbReduceMotion, true)
}
#endif
