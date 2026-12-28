//
//  FeedView.swift
//  wristband
//
//  B01 Feed tab (F7-02; called Discover from NL-1 until #144). Design: design/v4/screens/V4Home.dc.html and V4States.dc.html.
//  Native toolbar (wordmark, bell), search and the community feed.
//  Refresh triggers mirror Lineup: first appearance, pull-to-refresh, Feed becoming the
//  selected tab, Search closing while Feed is selected, returning from a pushed screen.
//

import SwiftUI

struct FeedView: View {

    @State private var viewModel: FeedViewModel
    @State private var social = WristbandSocialStore()
    @State private var repliesFor: ReplyTarget?
    @State private var selectedStory: DiscoverStory?
    @State private var eventAfterDismissal: Event?

    @Environment(AppShell.self) private var shell: AppShell?
    @State private var isFindingFriends = false
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride

    private var reduceMotion: Bool { systemReduceMotion || reduceMotionOverride }

    init(viewModel: FeedViewModel? = nil) {
        _viewModel = State(initialValue: viewModel ?? FeedViewModel())
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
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
            FriendProfileView(friend: friend)
        }
        .background(Color.wbPaper)
        .wbToast(Bindable(viewModel).toast)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { wordmark }
                .sharedBackgroundVisibility(.hidden)
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("Search", systemImage: "magnifyingglass") { shell?.isSearchPresented = true }
                bellButton
            }
        }
        .refreshable { await viewModel.refresh() }
        .task { await viewModel.load() }
        .task(id: viewModel.feedGeneration) { await viewModel.loadStories() }
        .task(id: viewModel.items.map(\.id)) {
            let ids = viewModel.items.compactMap { post -> UUID? in
                if case .community(let item) = post { return item.id }
                return nil
            }
            await social.loadCounts(for: ids)
        }
        .wbAnimation(Motion.standard, value: viewModel.lastNight)
        .sheet(isPresented: $isFindingFriends, onDismiss: { Task { await viewModel.refresh() } }) { FindFriendsSheet() }
        .sheet(item: $repliesFor) { target in
            WristbandRepliesSheet(wristbandID: target.id, social: social)
        }
        .fullScreenCover(item: $selectedStory, onDismiss: {
            if let event = eventAfterDismissal {
                eventAfterDismissal = nil
                viewModel.openEvent(event)
            }
        }) { story in
            StoryViewer(story: story, onOpenEvent: {
                eventAfterDismissal = story.event
                selectedStory = nil
            })
        }
        .onChange(of: shell?.selectedTab) { _, newTab in
            if newTab == .feed {
                Task { await viewModel.refresh() }
            } else {
                // The event can stay pushed when Done switches to Profile; pop it so Feed is clean on return.
                viewModel.pushedEvent = nil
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

    // MARK: Toolbar

    private var wordmark: some View {
        Text("wristband")
            .font(Font.wbWordmark(size: 26)) // V4Home: Bagel Fat One 26px, same as Splash
            .foregroundStyle(Color.wbInk)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge) // keeps the fixed-height bar from clipping
            .fixedSize() // the bar proposes too little width and Bagel truncates to "•••"
            .accessibilityAddTraits(.isHeader)
    }

    private var bellButton: some View {
        Button("Activity", systemImage: viewModel.hasUnreadActivity ? "bell.badge" : "bell") { viewModel.openActivity() }
            .symbolRenderingMode(.palette)
            // Palette gives a one-layer symbol the first style, so plain `bell` must get Ink first.
            .foregroundStyle(viewModel.hasUnreadActivity ? Color.wbOrange : Color.wbInk, Color.wbInk) // badge layer, bell layer
            .accessibilityValue(viewModel.hasUnreadActivity ? "Unread" : "")
            .accessibilityHint("Opens Activity")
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
            loaded
        }
    }

    private var emptyState: some View {
        WBEmptyState(
            title: "Better with friends.",
            message: "Follow a few people and their nights out show up here.",
            actionTitle: "Find friends",
            action: { isFindingFriends = true }
        ) { LinkedRings() }
        .padding(.horizontal, Spacing.lg)
    }

    @ViewBuilder
    private var loaded: some View {
        let now = Date()
        if let event = viewModel.lastNight {
            WereYouThereCard(
                event: event, now: now,
                onYes: { viewModel.openEvent(event, log: true) },
                onMissed: { viewModel.missLastNight() }
            )
            .padding(.horizontal, Spacing.lg)
            .padding(.top, Spacing.xs)
            .transition(.wbPop(0.9))
        }
        if !viewModel.stories.isEmpty {
            StoryRow(stories: viewModel.stories, onSelect: { selectedStory = $0 })
        }
        if viewModel.items.isEmpty && viewModel.stories.isEmpty {
            emptyState
        } else {
            let cards = viewModel.cards
            ForEach(cards) { card in
                Group {
                    switch card {
                    case .show(let show):
                        FeedCardView(
                            show: show,
                            now: now,
                            isLogged: viewModel.logged.contains(show.event.id),
                            onOpenEvent: { viewModel.openEvent(show.event) },
                            onOpenFriend: { viewModel.openFriend($0) },
                            onIWasThere: { viewModel.openEvent(show.event, log: true) },
                            social: social.counts(for: show.lead.id),
                            onLike: { Task { await social.toggleLike(wristbandID: show.lead.id) } },
                            onReplies: { repliesFor = ReplyTarget(id: show.lead.id) }
                        )
                    case .artist(let artist):
                        ArtistFeedCard(
                            post: artist,
                            isLogged: viewModel.logged.contains(artist.event.id),
                            onOpenEvent: { viewModel.openEvent(artist.event) },
                            onIWasThere: { viewModel.openEvent(artist.event, log: true) }
                        )
                    }
                }
                // Cards settle into place as they scroll up from the bottom. A post is nearly a screen
                // tall, so it settles as soon as its top shows.
                .scrollTransition(.animated(Motion.resolved(Motion.standard, reduceMotion: reduceMotion)).threshold(.visible(0.1))) { content, phase in
                    content
                        .opacity(phase == .bottomTrailing ? 0.3 : 1)
                        .scaleEffect(phase == .bottomTrailing && !reduceMotion ? 0.94 : 1)
                }
                if card.id != cards.last?.id {
                    FeedPostDivider()
                }
            }
            if viewModel.hasMore {
                if viewModel.isLoadingMore {
                    FeedSkeletonView(count: 1, label: "Loading more posts")
                } else {
                    Button("Load more posts") { Task { await viewModel.loadMore() } }
                        .buttonStyle(.wbFill)
                        .padding(.horizontal, Spacing.lg)
                }
            }
        }
    }

    private var errorState: some View {
        VStack(spacing: Spacing.md) {
            Text("We couldn't load Feed.")
                .wbType(.body)
                .foregroundStyle(Color.wbSecondary)
                .multilineTextAlignment(.center)
            Button("Retry") { Task { await viewModel.retry() } }
                .buttonStyle(.wbFill)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Spacing.lg)
        .padding(.top, Spacing.xxl)
    }
}

/// Three bands linked at the edges, each landing in turn.
private struct LinkedRings: View {
    @State private var hasLanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: -34) {
            ForEach(Array([BandStyle(hue: .pink, pattern: .stripes), BandStyle(hue: .blue, pattern: .dots),
                           BandStyle(hue: .yellow, pattern: .check)].enumerated()), id: \.offset) { index, style in
                WristbandRing(style: style, radiusX: 52, radiusY: 26, width: 18, pageColor: .clear)
                    .rotationEffect(.degrees(-8))
                    .offset(y: (index == 1 ? -14 : 0) + (hasLanded || reduceMotion ? 0 : -60))
                    .opacity(hasLanded ? 1 : 0)
                    .animation(Motion.resolved(Motion.arrival, reduceMotion: reduceMotion).delay(Double(index) * 0.1), value: hasLanded)
            }
        }
        .frame(height: 120)
        .onAppear { hasLanded = true }
    }
}

private struct ReplyTarget: Identifiable {
    let id: UUID
}

// MARK: - Skeleton

private struct FeedSkeletonView: View {
    private static let blockRadius: CGFloat = 6
    private static let lineHeight: CGFloat = 14
    private static let nameLineWidth: CGFloat = 150
    private static let shortLineWidth: CGFloat = 200
    private static let avatarDiameter: CGFloat = 36
    private static let rowGap: CGFloat = 10
    var count = 2
    var label = "Loading Feed"

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(0..<count, id: \.self) { index in
                if index > 0 { FeedPostDivider() }
                cardSkeleton
            }
        }
        .wbSkeleton(label)
    }

    private var cardSkeleton: some View {
        VStack(alignment: .leading, spacing: Self.rowGap) {
            HStack(spacing: Self.rowGap) {
                Circle().fill(Color.wbFill).frame(width: Self.avatarDiameter, height: Self.avatarDiameter)
                block(width: Self.nameLineWidth, height: Self.lineHeight, radius: Self.blockRadius)
            }
            .padding(.horizontal, Spacing.lg)
            Rectangle().fill(Color.wbFill).aspectRatio(4 / 5, contentMode: .fit)
            Group {
                block(width: nil, height: Self.lineHeight, radius: Self.blockRadius)
                block(width: Self.shortLineWidth, height: Self.lineHeight, radius: Self.blockRadius)
            }
            .padding(.horizontal, Spacing.lg)
        }
        .padding(.vertical, Spacing.md)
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
    var unread = 0

    var body: some View {
        let model = FeedViewModel(
            reader: PreviewFeedReader(mode: mode, unlogged: mode == .loaded ? [FeedFixtures.items()[2].event] : []),
            activity: PreviewActivityReader(mode: .unread(unread))
        )
        NavigationStack { FeedView(viewModel: model) }
            .environment(AppShell())
            .environment(AuthStore(client: nil))
            .environment(AppRouter())
    }
}

#Preview("Feed · loaded") { FeedPreview() }
#Preview("Feed · loading") { FeedPreview(mode: .loading) }
#Preview("Feed · error") { FeedPreview(mode: .failing) }
#Preview("Feed · empty") { FeedPreview(mode: .empty) }
#Preview("Feed · unread activity") { FeedPreview(unread: 2) }
#Preview("Feed · AX5") { FeedPreview().environment(\.dynamicTypeSize, .accessibility5) }
#endif
