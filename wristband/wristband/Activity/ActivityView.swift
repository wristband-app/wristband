//
//  ActivityView.swift
//  wristband
//
//  B15 Activity (F7-04). Design: design/v4/screens/V4Activity.dc.html and V4States.dc.html.
//  Pushed from the Feed bell. Back bar, large title, optional notifications-off banner,
//  then Today / This week / Earlier rows.
//

import SwiftUI

struct ActivityView: View {

    @State private var viewModel: ActivityViewModel
    @State private var pushedFriend: FriendRef?

    @Environment(FriendsStore.self) private var friends
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    init(viewModel: ActivityViewModel? = nil) {
        _viewModel = State(initialValue: viewModel ?? ActivityViewModel())
    }

    var body: some View {
        @Bindable var friends = friends
        VStack(spacing: 0) {
            backBar
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    Text("Activity")
                        .wbType(.largeTitle)
                        .foregroundStyle(Color.wbInk)
                        .accessibilityAddTraits(.isHeader)
                    if viewModel.showsPermissionBanner {
                        NotificationsOffBanner(onOpenSettings: openNotificationSettings, onDismiss: viewModel.dismissBanner)
                            .padding(.top, Spacing.md)
                    }
                    content
                }
                .padding(.horizontal, Spacing.lg)
                .padding(.bottom, Self.bottomPadding)
            }
            .refreshable { await viewModel.refresh() }
        }
        .background(Color.wbPaper)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $pushedFriend) { FriendProfileView(friend: $0, reservesTabBarSpace: false) }
        .wbToast(Bindable(viewModel).toast)
        .wbToast($friends.toast)
        .task {
            await viewModel.load()
            await viewModel.loadPermission()
        }
    }

    // MARK: Back bar

    private var backBar: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .imageScale(.large)
                    .fontWeight(.bold)
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(Color.wbInk)
                    .frame(minWidth: Self.touchTarget, minHeight: Self.touchTarget)
            }
            .accessibilityShowsLargeContentViewer()
            .accessibilityLabel("Back")
            Spacer()
        }
        .padding(.horizontal, Spacing.sm) // V4Activity: top bar padding 0 12px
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
                .wbType(.overline)
                .textCase(.uppercase)
                .foregroundStyle(Color.wbSecondary)
                .padding(.top, Self.sectionGap)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(group.items) { item in
                    ActivityRow(item: item, now: now, calendar: viewModel.calendar) {
                        guard pushedFriend == nil else { return }
                        pushedFriend = FriendRef(id: item.actorID, displayName: item.actorDisplayName, username: item.actorUsername)
                    }
                    if item.id != group.items.last?.id {
                        Rectangle().fill(Color.wbHairline).frame(height: 1)
                    }
                }
            }
            .padding(.top, Spacing.xxs)
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("No activity yet.")
                .wbType(.headline)
                .foregroundStyle(Color.wbInk)
            Text("When someone follows you or was at one of your shows, you'll see it here.")
                .wbType(.body)
                .foregroundStyle(Color.wbSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, Self.sectionGap)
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

    private static let sectionGap: CGFloat = 22 // V4Activity: section header margin-top 22px
    private static let bottomPadding: CGFloat = 40 // V4Activity: scroll padding 0 20px 40px
    private static let touchTarget: CGFloat = 44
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
        .redacted(reason: .placeholder)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading activity")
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

    @State private var friends: FriendsStore

    init(mode: PreviewActivityReader.Mode = .loaded, denied: Bool = false) {
        self.mode = mode
        self.denied = denied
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
        NavigationStack { ActivityView(viewModel: model) }
            .environment(friends)
    }
}

#Preview("Activity · loaded") { ActivityPreview() }
#Preview("Activity · empty") { ActivityPreview(mode: .empty) }
#Preview("Activity · error") { ActivityPreview(mode: .failing) }
#Preview("Activity · loading") { ActivityPreview(mode: .loading) }
#Preview("Activity · banner") { ActivityPreview(denied: true) }
#Preview("Activity · AX5") { ActivityPreview(denied: true).environment(\.dynamicTypeSize, .accessibility5) }
#endif
