//
//  FindFriendsSheet.swift
//  wristband
//
//  "Find friends" from an empty feed. Needs `FriendsStore` in the environment.
//

import SwiftUI

struct FindFriendsSheet: View {

    var people: PeopleSearchStore?
    @Environment(\.dismiss) private var dismiss
    @State private var pushedFriend: FriendRef?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    Text("Who do you go with?")
                        .wbType(.largeTitle)
                        .foregroundStyle(Color.wbInk)
                        .accessibilityAddTraits(.isHeader)
                    PeopleFinder(people: people, onOpen: { pushedFriend = $0 })
                }
                .padding(Spacing.lg)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.wbPaper)
            .navigationDestination(item: $pushedFriend) { FriendProfileView(friend: $0) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
    }
}

#if DEBUG
#Preview("Find friends") {
    FindFriendsSheet(people: PeopleSearchStore(searcher: PreviewPeopleSearch(), debounce: .zero,
                                               currentUserID: { PreviewFollowsClient.me }))
        .environment(FriendsStore(reader: PreviewFollowsClient(), writer: PreviewFollowsClient(),
                                  currentUserID: { PreviewFollowsClient.me }))
}
#endif
