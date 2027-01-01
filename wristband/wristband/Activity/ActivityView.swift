//
//  ActivityView.swift
//  wristband
//
//  B15 Activity (F7-04). Design: design/v8/Activity.dc.html.
//  Pushed from the Feed bell. Native back button, large title, optional notifications-off banner,
//  then Today / This week / Earlier rows.
//

import SwiftUI

struct ActivityView: View {

    @State private var viewModel: ActivityViewModel
    @State private var pushedFriend: FriendRef?
    @State private var pushedEvent: Event?

    @Environment(FriendsStore.self) private var friends
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    init(viewModel: ActivityViewModel? = nil) {
        _viewModel = State(initialValue: viewModel ?? ActivityViewModel())
    }

    var body: some View {
        @Bindable var friends = friends
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                Text("Activity")
                    .wbType(.largeTitle)
                    .foregroundStyle(Color.wbInk)
                    .accessibilityAddTraits(.isHeader)
                if viewModel.showsPermissionBanner {
                    NotificationsOffBanner(onOpenSettings: openNotificationSettings, onDismiss: viewModel.dismissBanner)
                        .padding(.top, Spacing.md)
                        .transition(.wbPop(0.95))
                }
                content
            }
            .wbAnimation(Motion.standard, value: viewModel.showsPermissionBanner)
            .wbAnimation(Motion.standard, value: viewModel.items.map(\.id))
            .padding(.horizontal, Spacing.lg)
            .padding(.bottom, Self.bottomPadding)
        }
        .refreshable { await viewModel.refresh() }
        .background(Color.wbPaper)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $pushedFriend) { FriendProfileView(friend: $0) }
        .navigationDestination(item: $pushedEvent) { EventDetailView(event: $0, openLogOnLoad: true) }
        // Collecting the show answers the invite.
        .onChange(of: pushedEvent) { _, event in
            if event == nil { Task { await viewModel.refresh() } }
        }
        .wbToast(Bindable(viewModel).toast)
        .wbToast($friends.toast)
        .task { await viewModel.start() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await viewModel.loadPermission() } }
        }
    }

    // MARK: States

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .loading:
            ActivitySkeletonView()
        case .failed:
            errorState
        case .loaded:
            if viewModel.items.isEmpty { emptyState } else { sections }
        }
    }

    private var sections: some View {
        let now = viewModel.currentDate
        return ForEach(viewModel.sections, id: \.section) { group in
            Text(group.section.title)
                .wbType(.title)
                .foregroundStyle(Color.wbInk)
                .padding(.top, Self.sectionGap)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(group.items) { item in
                    ActivityRow(item: item, now: now, calendar: viewModel.calendar, onOpenProfile: {
                        guard pushedFriend == nil else { return }
                        pushedFriend = FriendRef(id: item.actorID, displayName: item.actorDisplayName, username: item.actorUsername, avatarURL: item.actorAvatarURL)
                    }, onAddWristband: {
                        pushedEvent = item.event
                    }, onAnswer: { accept in
                        Task { await viewModel.answer(item, accept: accept) }
                    })
                }
            }
            .padding(.top, Spacing.xxs)
        }
    }

    private var emptyState: some View {
        VStack(spacing: Spacing.sm) {
            EmptyTower()
            Text("All quiet")
                .wbType(.emptyTitle)
                .foregroundStyle(Color.wbInk)
                .accessibilityAddTraits(.isHeader)
            Text("When someone follows you or was at one of your shows, you'll see it here.")
                .wbType(.body)
                .foregroundStyle(Color.wbSecondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.xxl)
    }

    private var errorState: some View {
        VStack(spacing: Spacing.md) {
            Text("We couldn't load your activity.")
                .wbType(.body)
                .foregroundStyle(Color.wbSecondary)
                .multilineTextAlignment(.center)
            Button("Retry") { Task { await viewModel.retry() } }
                .buttonStyle(.wbFill)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.xxl)
    }

    private func openNotificationSettings() {
        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
    }

    private static let sectionGap: CGFloat = Spacing.xl
    private static let bottomPadding: CGFloat = Spacing.xxl
}

// MARK: - Skeleton

/// Loading layout: four rows of a 44pt circle and two text bars.
private struct ActivitySkeletonView: View {

    private static let avatarDiameter: CGFloat = 44
    private static let lineHeight: CGFloat = 14
    private static let longLineWidth: CGFloat = 200
    private static let shortLineWidth: CGFloat = 120
    private static let blockRadius: CGFloat = 6

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(0..<4, id: \.self) { _ in
                HStack(spacing: Spacing.sm) {
                    Circle().fill(Color.wbFill).frame(width: Self.avatarDiameter, height: Self.avatarDiameter)
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        bar(width: Self.longLineWidth)
                        bar(width: Self.shortLineWidth)
                    }
                }
                .padding(.vertical, Spacing.sm)
            }
        }
        .padding(.top, Spacing.xl)
        .wbSkeleton("Loading activity")
    }

    private func bar(width: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: Self.blockRadius, style: .continuous)
            .fill(Color.wbFill)
            .frame(width: width, height: Self.lineHeight)
    }
}

// MARK: - Previews

#if DEBUG
private struct ActivityPreview: View {
    var mode: PreviewActivityReader.Mode = .loaded
    var denied = false
    var pushed = false

    @State private var friends: FriendsStore

    init(mode: PreviewActivityReader.Mode = .loaded, denied: Bool = false, pushed: Bool = false) {
        self.mode = mode
        self.denied = denied
        self.pushed = pushed
        let client = PreviewFollowsClient()
        _friends = State(initialValue: FriendsStore(
            reader: client, writer: client, currentUserID: { PreviewFollowsClient.me }))
    }

    var body: some View {
        let defaults = UserDefaults(suiteName: "activity-preview") ?? .standard
        let model = ActivityViewModel(
            reader: PreviewActivityReader(mode: mode),
            permission: PreviewNotificationPermission(denied: denied),
            defaults: defaults,
            calendar: Calendar(identifier: .gregorian)
        )
        NavigationStack {
            if pushed {
                Color.wbPaper.navigationDestination(isPresented: .constant(true)) { ActivityView(viewModel: model) }
            } else {
                ActivityView(viewModel: model)
            }
        }
            .environment(friends)
    }
}

#Preview("Activity · loaded") { ActivityPreview() }
#Preview("Activity · empty") { ActivityPreview(mode: .empty) }
#Preview("Activity · error") { ActivityPreview(mode: .failing) }
#Preview("Activity · loading") { ActivityPreview(mode: .loading) }
#Preview("Activity · banner") { ActivityPreview(denied: true) }
#Preview("Activity · pushed") { ActivityPreview(pushed: true) }
#Preview("Activity · AX5") { ActivityPreview(denied: true).environment(\.dynamicTypeSize, .accessibility5) }
#endif
