//
//  ProfileHeaderView.swift
//  wristband
//
//  Avatar, name, handle and follower counts (V4Profile lines 25-32).
//

import SwiftUI

struct ProfileHeaderView: View {

    let header: ProfileHeader
    /// Nil hides the counts line (the follows query failed).
    let followCounts: FollowCounts?
    var onTapFollowers: (() -> Void)? = nil
    var onTapFollowing: (() -> Void)? = nil

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(spacing: 14)) // V4Profile line 25: gap 14px
        layout {
            AvatarView(url: header.avatarURL, initial: header.initial, seed: header.userID, diameter: 68) // V4Profile: 68px
            VStack(alignment: .leading, spacing: 0) {
                Text(header.name)
                    .wbType(.profileName)
                    .foregroundStyle(Color.wbInk)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    .accessibilityAddTraits(.isHeader)
                if let handleLine = header.handleLine {
                    Text(handleLine)
                        .wbType(.profileHandle)
                        .foregroundStyle(Color.wbSecondary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                }
                if let followCounts {
                    countsLine(followCounts)
                        .padding(.top, Spacing.xxs)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func countsLine(_ counts: FollowCounts) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: 14)) // V4Profile line 31: gap 14px
        return layout {
            countControl(counts.followers, word: counts.followers == 1 ? "follower" : "followers", hint: "Opens followers list", action: onTapFollowers)
            countControl(counts.following, word: "following", hint: "Opens following list", action: onTapFollowing)
        }
        .wbType(.profileHandle)
        .foregroundStyle(Color.wbInkMuted)
    }

    @ViewBuilder
    private func countControl(_ number: Int, word: String, hint: String, action: (() -> Void)?) -> some View {
        if let action {
            Button(action: action) {
                count(number, word: word)
                    .frame(minHeight: Spacing.touchTarget, alignment: .center)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.vertical, -Spacing.xs)
            .accessibilityLabel("\(number) \(word)")
            .accessibilityHint(hint)
        } else {
            count(number, word: word)
                .accessibilityLabel("\(number) \(word)")
        }
    }

    private func count(_ number: Int, word: String) -> some View {
        Text("\(Text(number, format: .number).font(.wbProfileCount).foregroundStyle(Color.wbInk)) \(word)")
    }
}

#if DEBUG
// Previews use DEBUG-only fixtures, so they compile out of Release.
#Preview("ProfileHeaderView") {
    ProfileHeaderView(header: ProfileFixtures.header, followCounts: FollowCounts(followers: 86, following: 64))
        .padding(Spacing.lg)
        .background(Color.wbPaper)
}

#Preview("ProfileHeaderView · no city, no counts") {
    ProfileHeaderView(
        header: ProfileHeader(userID: UUID(), username: "sam", displayName: nil, city: nil),
        followCounts: nil
    )
    .padding(Spacing.lg)
    .background(Color.wbPaper)
}

#Preview("ProfileHeaderView · AX5") {
    ProfileHeaderView(header: ProfileFixtures.header, followCounts: FollowCounts(followers: 86, following: 64))
        .padding(Spacing.lg)
        .background(Color.wbPaper)
        .environment(\.dynamicTypeSize, .accessibility5)
}
#endif
