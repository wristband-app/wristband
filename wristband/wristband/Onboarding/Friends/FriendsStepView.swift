//
//  FriendsStepView.swift
//  wristband
//
//  Find friends (design/v8/People.dc.html).
//
//  Onboarding sits outside RootView, so this step owns and injects its own FriendsStore.
//

import SwiftUI

struct FriendsStepView: View {

    private static let searchTopGap: CGFloat = 20
    private static let contentTopPadding: CGFloat = 12
    private static let contentBottomPadding: CGFloat = 34

    @State private var friends: FriendsStore
    private let people: PeopleSearchStore?
    private let query: String
    private let onBack: () -> Void
    private let onDone: () -> Void

    init(userID: UUID?, onBack: @escaping () -> Void, onDone: @escaping () -> Void) {
        _friends = State(initialValue: FriendsStore())
        people = nil
        query = ""
        self.onBack = onBack
        self.onDone = onDone
    }

#if DEBUG
    /// Previews: injected stores keep them offline.
    init(friends: FriendsStore, people: PeopleSearchStore, query: String = "",
         onBack: @escaping () -> Void = {}, onDone: @escaping () -> Void = {}) {
        _friends = State(initialValue: friends)
        self.people = people
        self.query = query
        self.onBack = onBack
        self.onDone = onDone
    }
#endif

    var body: some View {
        VStack(spacing: 0) {
            OnboardingTopBar(current: OnboardingStep.friends.progressPosition, onBack: onBack, skipHint: "Skips finding friends", onSkip: onDone)

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 0) {
                    OnboardingTitle(title: "Who do you go with?")
                    PeopleFinder(people: people, query: query)
                        .padding(.top, Self.searchTopGap)
                }
                .padding(.horizontal, Spacing.lg)
                .padding(.top, Self.contentTopPadding)
                .padding(.bottom, Spacing.md)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Color.wbPaper)
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        .environment(friends)
        .wbToast($friends.toast)
    }

    // MARK: - Pieces

    private var bottomBar: some View {
        Button("Continue", action: onDone)
            .buttonStyle(.wbInk)
            .padding(.horizontal, Spacing.lg)
            .padding(.top, Spacing.sm)
            .padding(.bottom, Self.contentBottomPadding)
            .frame(maxWidth: .infinity)
            .background(Color.wbPaper)
    }
}

// MARK: - Previews

#if DEBUG
@MainActor
private func previewStep(mode: PreviewPeopleSearch.Mode = .loaded, query: String = "") -> FriendsStepView {
    let client = PreviewFollowsClient()
    return FriendsStepView(
        friends: FriendsStore(reader: client, writer: client, currentUserID: { PreviewFollowsClient.me }),
        people: PeopleSearchStore(searcher: PreviewPeopleSearch(mode: mode), debounce: .zero,
                                  currentUserID: { PreviewFollowsClient.me }),
        query: query
    )
}

#Preview("FriendsStepView, suggestions") { previewStep() }
#Preview("FriendsStepView, results") { previewStep(query: "ma") }
#Preview("FriendsStepView, no matches") { previewStep(mode: .empty, query: "zz") }
#Preview("FriendsStepView, error") { previewStep(mode: .failing, query: "ma") }
#Preview("FriendsStepView, AX5") {
    previewStep(query: "ma").environment(\.dynamicTypeSize, .accessibility5)
}
#Preview("FriendsStepView, Reduce Motion") {
    previewStep().environment(\.wbReduceMotion, true)
}
#endif
