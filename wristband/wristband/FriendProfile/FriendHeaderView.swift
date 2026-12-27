//
//  FriendHeaderView.swift
//  wristband
//
//  Avatar, name, "31 shows · 8.6 average" and "City · follows you" (design/v8/Friend.dc.html). Stacks at accessibility sizes.
//

import SwiftUI

struct FriendHeaderView: View {

    let header: FriendHeader
    let followsYou: Bool
    /// "31 shows · 8.6 average", once loaded.
    var summary: String?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let isAccessibilitySize = dynamicTypeSize.isAccessibilitySize
        let layout = isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(spacing: Spacing.md))
        let subtitle = header.subtitle(followsYou: followsYou)
        layout {
            AvatarView(url: header.avatarURL, initial: header.initials, seed: header.userID, diameter: 68)
            VStack(alignment: .leading, spacing: 0) {
                Text(header.name)
                    .wbType(.profileName)
                    .foregroundStyle(Color.wbInk)
                    .lineLimit(isAccessibilitySize ? nil : 1)
                ForEach([summary, subtitle].compactMap { $0 }, id: \.self) { line in
                    Text(line)
                        .wbType(.profileHandle)
                        .foregroundStyle(Color.wbSecondary)
                        .lineLimit(isAccessibilitySize ? nil : 1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([header.name, summary, subtitle].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(.isHeader)
    }
}

#if DEBUG
// Previews use DEBUG-only fixtures, so they compile out of Release.
#Preview("FriendHeaderView · city and follows you") {
    FriendHeaderView(header: FriendFixtures.header, followsYou: true, summary: "31 shows · 8.6 average")
        .padding(Spacing.lg)
        .background(Color.wbPaper)
}

#Preview("FriendHeaderView · no subtitle") {
    FriendHeaderView(header: FriendHeader(ref: FriendFixtures.ref), followsYou: false)
        .padding(Spacing.lg)
        .background(Color.wbPaper)
}

#Preview("FriendHeaderView · AX5") {
    FriendHeaderView(header: FriendFixtures.header, followsYou: true, summary: "31 shows · 8.6 average")
        .padding(Spacing.lg)
        .background(Color.wbPaper)
        .environment(\.dynamicTypeSize, .accessibility5)
}
#endif
