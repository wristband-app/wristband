//
//  ActivityRow.swift
//  wristband
//
//  One notification row (F7-04). Design: design/v8/Activity.dc.html.
//  Avatar, sentence with the time, the Follow back pill for follows or the show's ring, the unread dot.
//  An invite adds its answers underneath.
//

import SwiftUI

struct ActivityRow: View {

    let item: ActivityItem
    let now: Date
    let calendar: Calendar
    let onOpenProfile: () -> Void
    var onAddWristband: () -> Void = {}
    var onAnswer: (Bool) -> Void = { _ in }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private static let avatarDiameter: CGFloat = 44
    private static let dotDiameter: CGFloat = 8

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            if dynamicTypeSize.isAccessibilitySize {
                // Accessibility sizes: the pill drops under the text so nothing is squeezed.
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    HStack(spacing: Spacing.sm) {
                        summary
                        dot
                    }
                    pill
                }
            } else {
                HStack(spacing: Spacing.sm) {
                    summary
                    pill
                    dot
                }
            }
            if let invite = item.invite {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Spacing.xs) { answers(invite) }
                    VStack(alignment: .leading, spacing: Spacing.xs) { answers(invite) }
                }
                .padding(.leading, dynamicTypeSize.isAccessibilitySize ? 0 : Self.avatarDiameter + Spacing.sm)
            }
        }
        .padding(.vertical, Spacing.sm)
    }

    @ViewBuilder
    private func answers(_ invite: ShowInvite) -> some View {
        if !invite.collected {
            Button("Add yours", action: onAddWristband)
                .buttonStyle(WBPillButtonStyle(.ink))
                .accessibilityHint("Opens the show so you can collect your wristband")
        }
        if !invite.accepted {
            Button("Accept") { onAnswer(true) }
                .buttonStyle(.wbPill)
                .accessibilityLabel("Accept \(item.actorName)'s invite")
        }
        // Stays after accepting: collecting the show accepts for you, and you may not have gone together.
        Button("Not me") { onAnswer(false) }
            .buttonStyle(.wbPill)
            .accessibilityHint("Takes you off \(item.actorName)'s wristband")
    }

    /// Avatar and sentence: one VoiceOver element that opens the actor's profile.
    private var summary: some View {
        Button(action: onOpenProfile) {
            HStack(spacing: Spacing.sm) {
                AvatarView(url: item.actorAvatarURL, initial: item.initials, seed: item.actorID, diameter: Self.avatarDiameter, type: .avatarMedium)
                sentence
                    .wbType(.activityText)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.wbPress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel)
        .accessibilityHint("Opens \(item.actorName)'s profile")
        .accessibilityAddTraits(.isButton)
    }

    private var sentence: Text {
        let name = Text(verbatim: item.actorName).font(.wbActivityName).foregroundStyle(Color.wbInk)
        let rest = Text(verbatim: " \(item.actionText)").foregroundStyle(Color.wbInkMuted)
        let time = Text(verbatim: " · \(FeedTime.label(for: item.createdAt, now: now, calendar: calendar))")
            .foregroundStyle(Color.wbSecondary)
        return Text("\(name)\(rest)\(time)")
    }

    @ViewBuilder
    private var pill: some View {
        if item.kind == .follow {
            FollowButton(userID: item.actorID, name: item.actorName)
        } else if let event = item.event {
            WristbandThumbnail(style: BandStyle(eventID: event.id), size: 50)
        }
    }

    @ViewBuilder
    private var dot: some View {
        if item.isUnread {
            Circle()
                .fill(Color.wbOrange)
                .frame(width: Self.dotDiameter, height: Self.dotDiameter)
                .accessibilityHidden(true)
        }
    }

    private var spokenLabel: String {
        let time = FeedTime.spokenLabel(for: item.createdAt, now: now, calendar: calendar)
        return "\(item.isUnread ? "Unread. " : "")\(item.spokenText), \(time)"
    }
}

// MARK: - Previews

#if DEBUG
private struct ActivityRowPreview: View {
    @State private var friends: FriendsStore
    private let now = Date()

    init() {
        let client = PreviewFollowsClient()
        _friends = State(initialValue: FriendsStore(
            reader: client, writer: client, currentUserID: { PreviewFollowsClient.me }))
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach([ActivityFixtures.invite(now: now)] + ActivityFixtures.items(now: now)) {
                ActivityRow(item: $0, now: now, calendar: .current, onOpenProfile: {})
            }
        }
        .padding(.horizontal, Spacing.lg)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.wbPaper)
        .environment(friends)
    }
}

#Preview("ActivityRow") { ActivityRowPreview() }
#Preview("ActivityRow · AX5") { ActivityRowPreview().environment(\.dynamicTypeSize, .accessibility5) }
#endif
