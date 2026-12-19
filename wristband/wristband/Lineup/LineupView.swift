//
//  LineupView.swift
//  wristband
//
//  B12 My Shows tab, formerly Lineup (F6-01). Design: design/v4/screens/V4Lineup.dc.html.
//  A flat ranked list of your wristbands, best night first. Detail opens with the same
//  zoom + hidden tab bar as Profile. Refresh triggers mirror Profile: first appearance,
//  My Shows becoming the selected tab, Search closing while selected, pull-to-refresh.
//

import SwiftUI
import UIKit

struct LineupView: View {

    @State private var viewModel: LineupViewModel
    @State private var selected: ProfileWristband?
    @Namespace private var zoomNamespace
    @FocusState private var searching: Bool

    @Environment(AppShell.self) private var shell: AppShell?
    @Environment(PendingWristbandWritesStore.self) private var pendingStore: PendingWristbandWritesStore?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride

    private var reduceMotion: Bool { systemReduceMotion || reduceMotionOverride }

    init(viewModel: LineupViewModel? = nil) {
        _viewModel = State(initialValue: viewModel ?? LineupViewModel())
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                header
                content
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .contentMargins(.horizontal, Spacing.lg, for: .scrollContent) // V4Lineup: padding 0 20px
        .navigationDestination(item: $selected) { item in
            if reduceMotion {
                detail(for: item)
            } else {
                detail(for: item)
                    .navigationTransition(.zoom(sourceID: item.id, in: zoomNamespace))
            }
        }
        .onChange(of: selected != nil, initial: true) { _, isShown in
            if isShown { commitPendingRemoval() }
        }
        .background(Color.wbPaper)
        .wbToast(Bindable(viewModel.source).toast)
        .toolbar(.hidden, for: .navigationBar)
        .refreshable { await viewModel.refresh() }
        .task {
            viewModel.source.pendingWrites = pendingStore
            viewModel.source.backgroundActivity = Self.runInBackground
            await viewModel.load()
        }
        .onChange(of: voiceOverEnabled, initial: true) { _, enabled in
            viewModel.source.isVoiceOverRunning = enabled
        }
        .onChange(of: shell?.selectedTab) { _, newTab in
            if newTab == .myShows { Task { await viewModel.refresh() } }
        }
        .onChange(of: shell?.isSearchPresented) { oldValue, newValue in
            if oldValue == true, newValue == false, shell?.selectedTab == .myShows {
                Task { await viewModel.refresh() }
            }
            if newValue == true { commitPendingRemoval() }
        }
        .onDisappear { commitPendingRemoval() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { commitPendingRemoval() }
        }
        .onChange(of: viewModel.source.wristbands) { viewModel.recompute() }
        .sensoryFeedback(Haptics.delete(), trigger: viewModel.source.removalCount)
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
            collection: viewModel.source.wristbands,
            onUpdate: { viewModel.applyEdit($0) },
            onDelete: { selected = nil; viewModel.remove(item.id) }
        )
    }

    private func commitPendingRemoval() {
        Task { await viewModel.source.commitPendingRemoval() }
    }

    // MARK: Header

    private var showsScope: Bool { viewModel.state == .loaded && !viewModel.hasNoWristbands }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.sm) {
                    title.fixedSize()
                    Spacer(minLength: 0)
                    if showsScope { sortMenu.fixedSize() }
                }
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    title
                    if showsScope { sortMenu }
                }
            }
            .padding(.top, Spacing.touchTarget)
            if viewModel.state == .loading {
                Text("00 shows ranked · 0.0 average")
                    .wbType(.body)
                    .foregroundStyle(Color.wbSecondary)
                    .padding(.top, Spacing.xxs)
                    .redacted(reason: .placeholder)
                    .accessibilityHidden(true)
            } else if let summary = viewModel.summary {
                Text(summary)
                    .wbType(.body)
                    .foregroundStyle(Color.wbSecondary)
                    .padding(.top, Spacing.xxs)
            }
            if showsScope {
                HStack(spacing: Spacing.xs) {
                    searchField
                    Button {
                        searching = false
                        shell?.isSearchPresented = true
                    } label: {
                        Image(systemName: "plus")
                            .wbType(.headline)
                            .foregroundStyle(Color.wbInk)
                            .frame(minWidth: Spacing.touchTarget, minHeight: Spacing.touchTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Log a show")
                    .accessibilityHint("Opens event search")
                }
                .padding(.top, Spacing.md)
                WBSegmentedControl(
                    selection: scopeBinding,
                    options: LineupScope.allCases,
                    title: \.title,
                    accessibilityLabel: "Show filter"
                )
                .padding(.top, Spacing.sm)
                .padding(.bottom, Spacing.xs)
            }
        }
    }

    private var title: some View {
        Text("My Shows")
            .wbType(.largeTitle)
            .foregroundStyle(Color.wbInk)
            .accessibilityAddTraits(.isHeader)
    }

    private var sortMenu: some View {
        Menu {
            Picker("Sort shows", selection: Bindable(viewModel).sort) {
                ForEach(LineupSort.allCases, id: \.self) { sort in
                    Text(sort.rawValue).tag(sort)
                }
            }
        } label: {
            HStack(spacing: Spacing.xxs) {
                Text(viewModel.sort.rawValue)
                Image(systemName: "chevron.down")
            }
            .wbType(.exploreSort)
            .foregroundStyle(Color.wbInk)
            .frame(minHeight: Spacing.touchTarget)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Sort shows")
        .accessibilityValue(viewModel.sort.rawValue)
    }

    private var searchField: some View {
        SearchBar(
            query: Bindable(viewModel).query,
            isFocused: $searching,
            showsCancel: false,
            onSubmit: { searching = false },
            onCancel: { searching = false },
            onClear: { viewModel.query = "" },
            prompt: "Search my shows",
            searchLabel: "Search my shows by artist, show, tour, venue, city or year"
        )
    }

    private var scopeBinding: Binding<LineupScope> {
        Binding(
            get: { viewModel.scope },
            set: { newValue in
                withAnimation(Motion.resolved(Motion.standard, reduceMotion: reduceMotion)) {
                    viewModel.scope = newValue
                }
            }
        )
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
            if viewModel.hasNoWristbands {
                emptyState
            } else if viewModel.isEmptyForScope {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    scopeEmptyState
                    Button("Show all time") {
                        searching = false
                        viewModel.query = ""
                        scopeBinding.wrappedValue = .allTime
                    }
                    .buttonStyle(.wbFill)
                }
            } else if viewModel.hasNoMatches {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    Text("No matching shows")
                        .wbType(.headline)
                        .foregroundStyle(Color.wbInk)
                    Button("Clear search") {
                        viewModel.query = ""
                        searching = false
                    }
                        .buttonStyle(.wbFill)
                }
                .padding(.top, Spacing.xl)
            } else {
                rowList
            }
        }
    }

    private var rowList: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(viewModel.rows) { row in
                LineupRowView(
                    row: row,
                    year: viewModel.year(of: row),
                    spokenLabel: viewModel.spokenLabel(row),
                    zoomNamespace: zoomNamespace
                ) {
                    searching = false
                    selected = row.item
                }
            }
        }
        .wbAnimation(Motion.standard, value: viewModel.rows)
    }

    private var skeleton: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            ForEach(0..<5, id: \.self) { _ in
                RoundedRectangle(cornerRadius: Radius.row, style: .continuous)
                    .fill(Color.wbFill)
                    .frame(height: 56)
            }
        }
        .padding(.top, Spacing.md)
        .redacted(reason: .placeholder)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading your shows")
    }

    private var errorState: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text("We couldn't load your shows.")
                .wbType(.body)
                .foregroundStyle(Color.wbSecondary)
            Button("Retry") { Task { await viewModel.retry() } }
                .buttonStyle(.wbFill)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, Spacing.xxl)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("No wristbands yet")
                .wbType(.headline)
                .foregroundStyle(Color.wbInk)
                .accessibilityAddTraits(.isHeader)
            Text("Rank every show you've been to. Log one to get started.")
                .wbType(.body)
                .foregroundStyle(Color.wbSecondary)
            // Ink, not orange: it opens Search; it doesn't make a wristband.
            Button("Log a show") { shell?.isSearchPresented = true }
                .buttonStyle(.wbInk)
                .padding(.top, Spacing.xs)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, Spacing.md)
    }

    private var scopeEmptyState: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(viewModel.scope == .festivals ? "No festivals yet." : "No shows this year yet.")
                .wbType(.headline)
                .foregroundStyle(Color.wbInk)
            if viewModel.scope == .festivals {
                Text("Festival tagging is coming in a later update.")
                    .wbType(.body)
                    .foregroundStyle(Color.wbSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, Spacing.md)
    }
}

// MARK: - Previews

#if DEBUG
private struct LineupPreview: View {
    var mode: PreviewProfileReader.Mode = .loaded
    var scope: LineupScope = .allTime
    var removesFirst = false
    var query = ""
    var sort: LineupSort = .ranked

    var body: some View {
        let source = ProfileViewModel(
            reader: PreviewProfileReader(mode: mode),
            deleter: PreviewWristbandDeleter(),
            calendar: Calendar(identifier: .gregorian),
            refreshFailureMessage: "We couldn't refresh your shows."
        )
        let model = LineupViewModel(source: source, calendar: Calendar(identifier: .gregorian))
        NavigationStack { LineupView(viewModel: model) }
            .task {
                await model.load()
                model.scope = scope
                model.sort = sort
                model.query = query
                if removesFirst, let first = model.rows.first { model.remove(first.id) }
            }
            .environment(AppShell())
            .environment(AuthStore(client: nil))
            .environment(AppRouter())
    }
}

#Preview("Lineup · loaded") { LineupPreview() }
#Preview("My Shows · recent venue matches") { LineupPreview(query: "Rogers", sort: .recent) }
#Preview("My Shows · no matches") { LineupPreview(query: "Winter Garden") }
#Preview("Lineup · This year") { LineupPreview(scope: .thisYear) }
#Preview("Lineup · Festivals") { LineupPreview(scope: .festivals) }
#Preview("Lineup · removing") { LineupPreview(removesFirst: true) }
#Preview("Lineup · empty") { LineupPreview(mode: .empty) }
#Preview("Lineup · loading") { LineupPreview(mode: .loading) }
#Preview("Lineup · error") { LineupPreview(mode: .failing) }
#Preview("Lineup · AX5") { LineupPreview().environment(\.dynamicTypeSize, .accessibility5) }
#Preview("Lineup · Reduce Motion") { LineupPreview().environment(\.wbReduceMotion, true) }
#endif
