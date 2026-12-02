//
//  ExploreAvatarStack.swift
//  wristband
//
//  Up to three overlapping friend avatars, shared by the Explore card and the detail friends row.
//

import SwiftUI

struct ExploreAvatarStack: View {

    let friends: [FriendRef]

    private static let diameter: CGFloat = 24
    private static let overlap: CGFloat = 6
    private static let ringWidth: CGFloat = 2
    private static let maxAvatars = 3

    var body: some View {
        HStack(spacing: -Self.overlap) {
            ForEach(friends.prefix(Self.maxAvatars)) { friend in
                AvatarView(
                    url: friend.avatarURL,
                    initial: String((friend.displayName ?? friend.username ?? "?").prefix(1)).uppercased(),
                    seed: friend.id, diameter: Self.diameter, type: .overline
                )
                .overlay(Circle().strokeBorder(Color.wbPaper, lineWidth: Self.ringWidth))
            }
        }
    }
}
