//
//  FeedView.swift
//  wristband
//
//  B01 Feed (F7-02). Design: design/v4/screens/V4Home.dc.html and V4States.dc.html.
//  Header, search entry, "This week" carousel, Friends / Everyone control and the feed.
//  Refresh triggers mirror Lineup: first appearance, pull-to-refresh, Feed becoming the
//  selected tab, Search closing while Feed is selected, returning from a pushed screen.
//

import SwiftUI

struct FeedView: View {

    @State private var viewModel: FeedViewModel

    @Environment(AppShell.self) private var shell: AppShell?
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var reduceMotion: Bool { systemReduceMotion || reduceMotionOverride }

    init(viewModel: FeedViewModel? = nil) {
        _viewModel = State(initialValue: viewModel ?? FeedViewModel())
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                header
                FeedSearchEntry { shell?.isSearchPresented = true }
                    .padding(.horizontal, Spacing.lg)
                    .padding(.top, Spacing.xxs)
                content
            }
        }
        .navigationDestination(item: Bindable(viewModel).pushedEvent) {
            EventDetailView(event: $0, openLogOnLoad: viewModel.logOnOpen)
        }
        .navigationDestination(isPresented: Bindable(viewModel).isActivityPresented) {
            ActivityView()
        }
        .navigationDestination(item: Bindable(viewModel).pushedFriend) { friend in
            FriendProfileView(friend: friend, onEventShownChange: { viewModel.isFriendShowingEvent = $0 })
        }
        .onChange(of: viewModel.hidesTabBar, initial: true) { _, isShown in
            shell?.isTabBarHidden = isShown
        }
        .background(Color.wbPaper)
        .wbToast(Bindable(viewModel).toast)
        .safeAreaInset(edge: .bottom) {
            Color.clear.frame(height: FloatingTabBar.height + FloatingTabBar.bottomInset)
        }
        .toolbar(.hidden, for: .navigationBar)
        .refreshable { await viewModel.refresh() }
        .task { await viewModel.load() }
        .onChange(of: shell?.selectedTab) { _, newTab in
            if newTab == .feed {
                Task { await viewModel.refresh() }
            } else {
                // The event can stay pushed when Done switches to Profile; don't leave the tab bar hidden.
                viewModel.pushedEvent = nil
                viewModel.isActivityPresented = false
            }
        }
        .onChange(of: viewModel.hasPushedScreen) { wasPushed, isPushed in
            // `.task` no longer reloads on a pop, so refresh (keeps content, toasts on failure).
            if wasPushed, !isPushed, shell?.selectedTab == .feed { Task { await viewModel.refresh() } }
        }
        .onChange(of: shell?.isSearchPresented) { oldValue, newValue in
            if oldValue == true, newValue == false, shell?.selectedTab == .feed {
                Task { await viewModel.refresh() }
            }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack {
            Text("wristband")
                .font(Font.wbWordmark(size: 26)) // V4Home: Bagel Fat One 26px, same as Splash
                .foregroundStyle(Color.wbInk)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Spacing.sm)
            Button { viewModel.openActivity() } label: {
                Image(systemName: "bell")
                    .font(.wbTitle)
                    .foregroundStyle(Color.wbInk)
                    .frame(minWidth: Self.touchTarget, minHeight: Self.touchTarget)
                    .overlay(alignment: .topTrailing) { if viewModel.hasUnreadActivity { unreadDot } }
            }
            .buttonStyle(.wbPress)
            .accessibilityLabel("Activity")
            .accessibilityValue(viewModel.hasUnreadActivity ? "Unread" : "")
            .accessibilityHint("Opens Activity")
        }
        .frame(minHeight: Self.touchTarget)
        .padding(.horizontal, Spacing.lg)
    }

    /// V4Home bell: 9px dot with a 2px Paper ring, right 10 / top 9 inside the 44pt target.
    private var unreadDot: some View {
        Circle()
            .fill(Color.wbOrange)
            .frame(width: Self.unreadDotDiameter, height: Self.unreadDotDiameter)
            .padding(Self.unreadDotRing)
            .background(Circle().fill(Color.wbPaper))
            .padding(.top, Self.unreadDotTop - Self.unreadDotRing)
            .padding(.trailing, Self.unreadDotTrailing - Self.unreadDotRing)
            .accessibilityHidden(true)
    }

    // MARK: States

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .loading:
            FeedSkeletonView()
        case .failed:
            errorState
        case .loaded:
            if viewModel.isNewAccount {
                newAccountState
            } else {
                loaded
            }
        }
    }

    /// Centred in the screen at normal sizes; at accessibility sizes it flows from the top so it can scroll.
    @ViewBuilder
    private var newAccountState: some View {
        let empty = FeedEmptyStateView { shell?.isSearchPresented = true }
            .padding(.horizontal, Spacing.lg)
        if dynamicTypeSize.isAccessibilitySize {
            empty.padding(.top, Spacing.xl)
        } else {
            empty.containerRelativeFrame(.vertical, alignment: .center) { height, _ in height * Self.emptyStateHeightShare }
        }
    }

    private var loaded: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !viewModel.thisWeek.isEmpty {
                ThisWeekCarousel(
                    events: viewModel.thisWeek,
                    onSelect: { viewModel.openEvent($0) },
                    onSeeAll: { shell?.isSearchPresented = true }
                )
                .padding(.top, Self.sectionGap)
            }
            WBSegmentedControl(
                selection: scopeBinding,
                options: FeedScope.allCases,
                title: \.title,
                accessibilityLabel: "Feed"
            )
            .padding(.horizontal, Spacing.lg)
            .padding(.top, Spacing.xl)    // V4Home line 54: margin 24px 0 14px
            .padding(.bottom, Self.controlBottomGap)
            scopeContent
        }
    }

    @ViewBuilder
    private var scopeContent: some View {
        if viewModel.scope == .everyone {
            Text("Everyone's wristbands are coming later. For now, the feed shows people you follow.")
                .wbType(.body)
                .foregroundStyle(Color.wbSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, Spacing.lg)
                .padding(.top, Spacing.md)
        } else if viewModel.items.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("No wristbands from friends yet.")
                    .wbType(.headline)
                    .foregroundStyle(Color.wbInk)
                Text("When people you follow log a show, it shows up here.")
                    .wbType(.body)
                    .foregroundStyle(Color.wbSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spacing.lg)
        } else {
            let now = Date()
            VStack(alignment: .leading, spacing: 0) {
                ForEach(viewModel.items) { item in
                    FeedCardView(
                        item: item,
                        now: now,
                        onOpenEvent: { viewModel.openEvent(item.event) },
                        onOpenFriend: { viewModel.openFriend(FriendRef(id: item.ownerID, displayName: item.ownerDisplayName, username: item.ownerUsername, avatarURL: item.ownerAvatarURL)) },
                        onIWasThere: { viewModel.openEvent(item.event, log: true) }
                    )
                }
            }
            .padding(.horizontal, Spacing.lg)
        }
    }

    private var errorState: some View {
        VStack(spacing: Spacing.md) {
            Text("We couldn't load your feed.")
                .wbType(.body)
                .foregroundStyle(Color.wbSecondary)
                .multilineTextAlignment(.center)
            Button("Retry") { Task { await viewModel.retry() } }
                .buttonStyle(.wbFill)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.xxl)
    }

    private var scopeBinding: Binding<FeedScope> {
        Binding(
            get: { viewModel.scope },
            set: { newValue in
                withAnimation(Motion.resolved(Motion.standard, reduceMotion: reduceMotion)) {
                    viewModel.scope = newValue
                }
            }
        )
    }

    private static let sectionGap: CGFloat = 22 // V4Home line 30: margin-top 22px
    private static let touchTarget: CGFloat = 44
    private static let unreadDotDiameter: CGFloat = 9 // V4Home bell dot: 9px
    private static let unreadDotRing: CGFloat = 2     // V4Home bell dot: 0 0 0 2px ring
    private static let unreadDotTop: CGFloat = 9      // V4Home bell dot: top 9px
    private static let unreadDotTrailing: CGFloat = 10 // V4Home bell dot: right 10px
    private static let controlBottomGap: CGFloat = 14 // V4Home line 54: margin 24px 0 14px
    private static let emptyStateHeightShare: CGFloat = 0.7
}

// MARK: - Skeleton

/// Loading layout (V4States "Loading"): title bar, three tiles, control bar and two card skeletons.
private struct FeedSkeletonView: View {

    @ScaledMetric(relativeTo: .headline) private var tileWidth: CGFloat = 148
    private static let tileHeight: CGFloat = 196  // V4States line 37
    private static let controlHeight: CGFloat = 36 // V4States line 38
    private static let bandHeight: CGFloat = 56    // WristbandView row height
    private static let blockRadius: CGFloat = 6
    private static let maxTileWidthShare: CGFloat = 0.8
    private static let tileGap: CGFloat = 10       // V4States line 37: gap 10px
    private static let titleBarWidth: CGFloat = 150
    private static let titleBarHeight: CGFloat = 20
    private static let lineHeight: CGFloat = 14
    private static let nameLineWidth: CGFloat = 150
    private static let shortLineWidth: CGFloat = 200
    private static let avatarDiameter: CGFloat = 36
    private static let rowGap: CGFloat = 10
    private static let sectionGap: CGFloat = 22
    private static let controlBottomGap: CGFloat = 14

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            block(width: Self.titleBarWidth, height: Self.titleBarHeight, radius: Self.blockRadius)
                .padding(.horizontal, Spacing.lg)
                .padding(.top, Self.sectionGap)
            ScrollView(.horizontal) {
                HStack(spacing: Self.tileGap) {
                    ForEach(0..<3, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: Radius.poster, style: .continuous)
                            .fill(Color.wbFill)
                            .containerRelativeFrame(.horizontal, alignment: .leading) { length, _ in min(tileWidth, length * Self.maxTileWidthShare) }
                            .frame(height: Self.tileHeight)
                    }
                }
                .padding(.horizontal, Spacing.lg)
            }
            .scrollDisabled(true)
            .scrollIndicators(.hidden)
            .padding(.top, Spacing.sm)
            RoundedRectangle(cornerRadius: Radius.row, style: .continuous)
                .fill(Color.wbFill)
                .frame(height: Self.controlHeight)
                .padding(.horizontal, Spacing.lg)
                .padding(.top, Spacing.xl)
                .padding(.bottom, Self.controlBottomGap)
            ForEach(0..<2, id: \.self) { _ in cardSkeleton }
        }
        .redacted(reason: .placeholder)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading your feed")
    }

    private var cardSkeleton: some View {
        VStack(alignment: .leading, spacing: Self.rowGap) {
            HStack(spacing: Self.rowGap) {
                Circle().fill(Color.wbFill).frame(width: Self.avatarDiameter, height: Self.avatarDiameter)
                block(width: Self.nameLineWidth, height: Self.lineHeight, radius: Self.blockRadius)
            }
            RoundedRectangle(cornerRadius: Radius.row, style: .continuous)
                .fill(Color.wbFill)
                .frame(height: Self.bandHeight)
            block(width: nil, height: Self.lineHeight, radius: Self.blockRadius)
            block(width: Self.shortLineWidth, height: Self.lineHeight, radius: Self.blockRadius)
        }
        .padding(.vertical, Spacing.md)
        .padding(.horizontal, Spacing.lg)
        .overlay(alignment: .top) { Rectangle().fill(Color.wbHairline).frame(height: 1).padding(.horizontal, Spacing.lg) }
    }

    private func block(width: CGFloat?, height: CGFloat, radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(Color.wbFill)
            .frame(width: width, height: height)
    }
}

// MARK: - Previews

#if DEBUG
private struct FeedPreview: View {
    var mode: PreviewFeedReader.Mode = .loaded
    var scope: FeedScope = .friends
    var unread = 0

    var body: some View {
        let model = FeedViewModel(
            reader: PreviewFeedReader(mode: mode),
            activity: PreviewActivityReader(mode: .unread(unread)),
            calendar: Calendar(identifier: .gregorian)
        )
        NavigationStack { FeedView(viewModel: model) }
            .task {
                await model.load()
                model.scope = scope
            }
            .environment(AppShell())
            .environment(AuthStore(client: nil))
            .environment(AppRouter())
    }
}

#Preview("Feed · loaded") { FeedPreview() }
#Preview("Feed · loading") { FeedPreview(mode: .loading) }
#Preview("Feed · error") { FeedPreview(mode: .failing) }
#Preview("Feed · new account") { FeedPreview(mode: .newAccount) }
#Preview("Feed · no friend activity") { FeedPreview(mode: .noFriendActivity) }
#Preview("Feed · Everyone") { FeedPreview(scope: .everyone) }
#Preview("Feed · no carousel") { FeedPreview(mode: .noCarousel) }
#Preview("Feed · unread activity") { FeedPreview(unread: 2) }
#Preview("Feed · AX5") { FeedPreview().environment(\.dynamicTypeSize, .accessibility5) }
#endif
