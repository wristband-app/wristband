//
//  StackView.swift
//  wristband
//
//  The Stack tab: you, your tower of wristbands, and every show you've been to, ranked or by
//  year. Design: design/v8/Stack.dc.html and Ranked.dc.html. Replaces My Shows and Profile.
//
//  Refresh triggers: first appearance, Stack becoming the selected tab, the Search sheet
//  closing while Stack is selected, and pull-to-refresh. The tab view keeps tabs alive, so
//  `.task` alone would never pick up a wristband collected through Search.
//

import SwiftUI
import UIKit

enum StackSection: String, CaseIterable, Identifiable {
    case ranked = "Ranked"
    case shows = "Shows"
    var id: Self { self }
}

struct StackView: View {

    @State private var viewModel: LineupViewModel
    @State private var checklist: ChecklistViewModel
    @State private var section: StackSection
    @State private var isLooking = false
    @State private var showSettings = false
    @State private var selected: ProfileWristband?
    @State private var connectionsTab: ProfileConnectionsTab?
    @State private var shownRecap: YearRecap?
    @State private var openSwipeID: UUID?
    @Namespace private var bandZoom

    // Optional so previews that don't inject AppShell still compile.
    @Environment(AppShell.self) private var shell: AppShell?
    @Environment(PendingWristbandWritesStore.self) private var pendingStore: PendingWristbandWritesStore?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride

    private var reduceMotion: Bool { systemReduceMotion || reduceMotionOverride }
    private var profile: ProfileViewModel { viewModel.source }

    init(viewModel: LineupViewModel? = nil, checklist: ChecklistViewModel? = nil, section: StackSection = .ranked) {
        _checklist = State(initialValue: checklist ?? ChecklistViewModel())
        _viewModel = State(initialValue: viewModel ?? LineupViewModel())
        _section = State(initialValue: section)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                content
            }
            .padding(.top, Spacing.xs)
            .padding(.bottom, Spacing.xl)
        }
        .scrollDismissesKeyboard(.interactively)
        .contentMargins(.horizontal, Spacing.lg, for: .scrollContent)
        .background(Color.wbPaper)
        .toolbar(.hidden, for: .navigationBar)
        // Zoom from the tapped band; a standard push under Reduce Motion.
        .navigationDestination(item: $selected) { item in
            if reduceMotion {
                detail(for: item)
            } else {
                detail(for: item).navigationTransition(.zoom(sourceID: item.id, in: bandZoom))
            }
        }
        .navigationDestination(item: $connectionsTab) { tab in
            ProfileConnectionsView(userID: profile.header?.userID, initialTab: tab)
        }
        .wbToast(Bindable(profile).toast)
        .refreshable { await refresh() }
        .task {
            profile.pendingWrites = pendingStore
            profile.backgroundActivity = Self.runInBackground
            await viewModel.load()
            await loadChecklist()
        }
        .onChange(of: voiceOverEnabled, initial: true) { _, enabled in
            profile.isVoiceOverRunning = enabled
        }
        .onChange(of: shell?.selectedTab) { _, tab in
            if tab == .stack { Task { await refresh() } }
        }
        .onChange(of: shell?.isSearchPresented) { wasOpen, isOpen in
            if wasOpen == true, isOpen == false, shell?.selectedTab == .stack {
                Task { await refresh() }
            }
            if isOpen == true { commitPendingRemoval() }
        }
        .onChange(of: selected != nil) { _, isShown in
            if isShown { commitPendingRemoval() }
        }
        .onChange(of: connectionsTab) { old, new in
            if new != nil { commitPendingRemoval() }
            if old != nil, new == nil { Task { await refresh() } }
        }
        .onChange(of: showSettings) { _, isShown in
            if isShown { commitPendingRemoval() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { commitPendingRemoval() }
            // Left open overnight, the last getting started step opens when you come back.
            if phase == .active { Task { await loadChecklist() } }
        }
        .onDisappear { commitPendingRemoval() }
        .onChange(of: profile.wristbands) {
            viewModel.recompute()
            checklist.endIfDone(profile.wristbands)
        }
        .onChange(of: checklist.toast) { _, toast in
            if let toast { profile.toast = toast }
        }
        .fullScreenCover(isPresented: $isLooking) {
            ReadyStepView(
                events: checklist.available(profile.wristbands) ?? [],
                onClose: { isLooking = false },
                onDone: { _ in
                    isLooking = false
                    checklist.finishLooking(profile.wristbands)
                    Task { await refresh() }
                }
            )
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheet(wristbandCount: viewModel.state == .loaded ? profile.wristbands.count : nil)
        }
        .fullScreenCover(item: $shownRecap) { YearRecapView(recap: $0) }
        // Fire haptic only on false → true (sheet opening). Dismiss produces no haptic.
        .sensoryFeedback(Haptics.sheetOpen(), trigger: showSettings) { _, new in new }
        // On the screen, not the row: the row leaves the tree in the same update.
        .sensoryFeedback(Haptics.delete(), trigger: profile.removalCount)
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
            collection: profile.wristbands,
            onUpdate: { viewModel.applyEdit($0) },
            onDelete: { selected = nil; viewModel.remove(item.id) }
        )
    }

    // MARK: Getting started

    private func refresh() async {
        await viewModel.refresh()
        await loadChecklist()
    }

    private func loadChecklist() async {
        await checklist.load(for: profile.header?.userID, wristbands: profile.wristbands)
    }

    private var checklistSteps: some View {
        ChecklistView(model: checklist, wristbands: profile.wristbands, onAction: start) {
            Task {
                guard await !checklist.remind() else { return }
                profile.toast = WBToastContent(message: "Notifications are off for Wristband.", variant: .error, actionTitle: "Settings") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                }
            }
        }
        .transition(.opacity)
    }

    private func start(_ step: ChecklistStep) {
        switch step {
        case .collect: shell?.isSearchPresented = true
        case .rate: selected = profile.wristbands.first { $0.score == nil }
        case .plan: shell?.selectedTab = .explore
        case .look: commitPendingRemoval(); isLooking = true
        }
    }

    /// Ends the Undo window early (Search, Settings, another tab) so the server agrees with the screen.
    private func commitPendingRemoval() {
        Task { await profile.commitPendingRemoval() }
    }

    // MARK: States

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .loading:
            skeleton
        case .failed:
            header(nil)
            errorState
        case .loaded:
            header(profile.header)
            let hasChecklist = checklist.checklist != nil
            if viewModel.hasNoWristbands {
                if hasChecklist {
                    EmptyTower().frame(maxWidth: .infinity)
                    checklistSteps
                } else {
                    emptyState
                }
            } else {
                towerAndStats
                if hasChecklist { checklistSteps }
                if let recap = viewModel.recap { recapRow(recap) }
                sectionPicker
                Group {
                    switch section {
                    case .shows: showsList
                    case .ranked:
                        StackRankedSection(viewModel: viewModel, zoomNamespace: bandZoom) { selected = $0 }
                    }
                }
                .transition(.opacity)
            }
        }
    }

    // MARK: Header

    private func header(_ header: ProfileHeader?) -> some View {
        HStack(spacing: Spacing.sm) {
            if let header {
                AvatarView(url: header.avatarURL, initial: header.initial, seed: header.userID, diameter: 44, type: .groupTitle)
                VStack(alignment: .leading, spacing: 0) {
                    Text(header.name)
                        .wbType(.groupTitle)
                        .foregroundStyle(Color.wbInk)
                        .lineLimit(1)
                        .accessibilityAddTraits(.isHeader)
                    if let counts = profile.followCounts { followLine(counts) }
                }
            }
            Spacer(minLength: 0)
            WBCircleButton("Settings", systemImage: "gearshape") { showSettings = true }
        }
        .frame(minHeight: 52)
    }

    private func followLine(_ counts: FollowCounts) -> some View {
        let isStacked = dynamicTypeSize.isAccessibilitySize
        let layout = isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: Spacing.xxs))
        return layout {
            followButton("\(counts.followers) \(counts.followers == 1 ? "follower" : "followers")", tab: .followers)
            if !isStacked { Text("·").accessibilityHidden(true) }
            followButton("\(counts.following) following", tab: .following)
        }
        .wbType(.meta)
        .foregroundStyle(Color.wbSecondary)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    private func followButton(_ title: String, tab: ProfileConnectionsTab) -> some View {
        Button(title) { connectionsTab = tab }
            .buttonStyle(.plain)
            // A 44pt target without a 44pt line.
            .padding(.vertical, Spacing.sm)
            .contentShape(.rect)
            .padding(.vertical, -Spacing.sm)
    }

    // MARK: Tower

    private var towerAndStats: some View {
        // Beside the tower the numbers line up on the right margin; stacked under it, on the left.
        let isStacked = dynamicTypeSize.isAccessibilitySize
        let layout = isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.md))
            : AnyLayout(HStackLayout(spacing: Spacing.md))
        let side: HorizontalAlignment = isStacked ? .leading : .trailing
        let stats = profile.stats
        return layout {
            WristbandTower(
                bands: viewModel.tower,
                radiusX: 88,
                label: "Your stack of \(ProfileInsights.showsText(stats.shows))"
            )
            .padding(.leading, -Spacing.xs) // the band's edge meets the left margin
            VStack(alignment: side, spacing: Spacing.lg) {
                stat("\(stats.shows)", stats.shows == 1 ? "show" : "shows", side)
                stat(stats.averageText, "average", side)
                    .accessibilityLabel(stats.averageText == "–" ? "No average yet" : "Average score \(stats.averageText)")
                Button { connectionsTab = .artists } label: {
                    stat("\(stats.artists)", stats.artists == 1 ? "artist" : "artists", side)
                }
                .buttonStyle(.wbPress)
                .accessibilityHint("Opens followed artists")
            }
            .frame(maxWidth: .infinity, alignment: Alignment(horizontal: side, vertical: .center))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func recapRow(_ recap: YearRecap) -> some View {
        Button { shownRecap = recap } label: {
            HStack(spacing: Spacing.sm) {
                HStack(spacing: -18) {
                    ForEach(Array(recap.months.compactMap { $0 }.suffix(3).enumerated()), id: \.offset) { _, style in
                        WristbandThumbnail(style: style, size: 40, pageColor: .wbInk)
                    }
                }
                Text(recap.isCurrentYear ? "Your \(String(recap.year)) so far" : "Your \(String(recap.year))")
                    .wbType(.headline)
                    .foregroundStyle(Color.wbPaper)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").foregroundStyle(Color.wbNightSecondary).accessibilityHidden(true)
            }
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.xs)
            .frame(minHeight: 60)
            .background(Color.wbInk, in: .rect(cornerRadius: 30, style: .continuous))
        }
        .buttonStyle(.wbPress)
    }

    private func stat(_ value: String, _ label: String, _ side: HorizontalAlignment) -> some View {
        VStack(alignment: side, spacing: 0) {
            Text(value)
                .wbType(.bigStat)
                .foregroundStyle(Color.wbInk)
                .contentTransition(.numericText())
                .wbAnimation(Motion.standard, value: value)
            Text(label)
                .wbType(.meta)
                .foregroundStyle(Color.wbSecondary)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var sectionPicker: some View {
        WBSegmentedControl(
            selection: Binding(
                get: { section },
                set: { new in
                    openSwipeID = nil
                    withAnimation(Motion.resolved(Motion.standard, reduceMotion: reduceMotion)) { section = new }
                }
            ),
            options: StackSection.allCases,
            title: \.rawValue,
            accessibilityLabel: "Your shows"
        )
    }

    // MARK: Shows

    private var showsList: some View {
        LazyVStack(alignment: .leading, spacing: Spacing.lg) {
            ForEach(profile.groups) { group in
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(group.title).wbType(.groupTitle).foregroundStyle(Color.wbInk)
                        Spacer()
                        Text(group.subtitle).wbType(.meta).foregroundStyle(Color.wbSecondary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                    ForEach(group.items) { item in
                        SwipeToDeleteRow(id: item.id, openID: $openSwipeID, onDelete: { viewModel.remove(item.id) }) {
                            Button { open(item) } label: {
                                WristbandView(wristband: item.wristband, size: .row, variant: .yours)
                                    .matchedTransitionSource(id: item.id, in: bandZoom)
                            }
                            .buttonStyle(.wbPress)
                            .accessibilityHint("Opens this wristband")
                        }
                        .transition(rowTransition(item.id))
                    }
                }
            }
        }
        .wbAnimation(Motion.standard, value: profile.groups)
    }

    /// A band put back by Undo returns the way it left.
    private func rowTransition(_ id: UUID) -> AnyTransition {
        guard id == profile.restoredID, !reduceMotion else { return .opacity }
        return .asymmetric(insertion: .move(edge: .leading).combined(with: .opacity), removal: .opacity)
    }

    /// A swiped-open row closes first (iOS Mail behaviour).
    private func open(_ item: ProfileWristband) {
        if openSwipeID != nil { openSwipeID = nil } else { selected = item }
    }

    // MARK: Empty, loading, error

    private var emptyState: some View {
        WBEmptyState(
            title: "Your first band goes here.",
            message: "Think of the last show you went to. Start with that one.",
            actionTitle: "Log your last show",
            action: { shell?.isSearchPresented = true }
        ) {
            EmptyTower()
        }
    }

    private var skeleton: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            HStack(spacing: Spacing.sm) {
                Circle().fill(Color.wbFill).frame(width: 44, height: 44)
                Capsule().fill(Color.wbFill).frame(width: 140, height: 20)
            }
            EmptyTower()
            ForEach(0..<4, id: \.self) { _ in
                Capsule().fill(Color.wbFill).frame(height: 64)
            }
        }
        .wbSkeleton("Loading your stack")
    }

    private var errorState: some View {
        VStack(spacing: Spacing.md) {
            Text("We couldn't load your stack.")
                .wbType(.body)
                .foregroundStyle(Color.wbSecondary)
            Button("Try again") { Task { await viewModel.retry() } }
                .buttonStyle(.wbFill)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.xxl)
    }
}

// MARK: - Previews

#if DEBUG
private struct StackPreview: View {
    var mode: PreviewProfileReader.Mode = .loaded
    var section: StackSection = .ranked
    var scope: LineupScope = .allTime
    var query = ""
    var checklist: ChecklistViewModel?

    var body: some View {
        let calendar = Calendar(identifier: .gregorian)
        let model = LineupViewModel(
            source: ProfileViewModel(
                reader: PreviewProfileReader(mode: mode), deleter: PreviewWristbandDeleter(), calendar: calendar
            ),
            calendar: calendar
        )
        NavigationStack { StackView(viewModel: model, checklist: checklist, section: section) }
            .task {
                model.scope = scope
                model.query = query
            }
            .environment(AppShell())
            .environment(AuthStore(client: nil))
            .environment(AppRouter())
    }
}

#Preview("Stack · ranked") { StackPreview() }
#Preview("Stack · shows") { StackPreview(section: .shows) }
#Preview("Stack · no matches") { StackPreview(section: .ranked, query: "Winter Garden") }
#Preview("Stack · no festivals") { StackPreview(section: .ranked, scope: .festivals) }
#Preview("Stack · empty") { StackPreview(mode: .empty) }
#Preview("Stack · getting started") { StackPreview(checklist: .preview(day: 2)) }
#Preview("Stack · getting started, empty") { StackPreview(mode: .empty, checklist: .preview()) }
#Preview("Stack · loading") { StackPreview(mode: .loading) }
#Preview("Stack · error") { StackPreview(mode: .failing) }
#Preview("Stack · AX5") { StackPreview().environment(\.dynamicTypeSize, .accessibility5) }
#Preview("Stack · ranked AX5") { StackPreview(section: .ranked).environment(\.dynamicTypeSize, .accessibility5) }
#Preview("Stack · Reduce Motion") { StackPreview().environment(\.wbReduceMotion, true) }
#endif
