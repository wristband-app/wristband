//
//  FriendsStepView.swift
//  wristband
//
//  A13 Find your people (F9-05), "Step 5 of 6".
//  Design reference: design/v4/screens/V4Friends.dc.html. The search field takes the slot of the
//  "Check your contacts" card (contacts matching is deferred). Off-grid values are HTML values.
//
//  Onboarding sits outside RootView, so this step owns and injects its own FriendsStore.
//

import SwiftUI

struct FriendsStepView: View {

    private static let subtitleTopGap: CGFloat = 10
    private static let searchTopGap: CGFloat = 20
    private static let searchHeight: CGFloat = 48
    private static let focusStroke: CGFloat = 1.5
    private static let sectionTopGap: CGFloat = 24
    private static let contentTopPadding: CGFloat = 12
    private static let contentBottomPadding: CGFloat = 34

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var friends: FriendsStore
    @State private var people: PeopleSearchStore
    @State private var query: String
    @FocusState private var isSearchFocused: Bool
    private let onBack: () -> Void
    private let onDone: () -> Void

    init(userID: UUID?, onBack: @escaping () -> Void, onDone: @escaping () -> Void) {
        _friends = State(initialValue: FriendsStore())
        _people = State(initialValue: PeopleSearchStore())
        _query = State(initialValue: "")
        self.onBack = onBack
        self.onDone = onDone
    }

#if DEBUG
    /// Previews: injected stores keep them offline.
    init(friends: FriendsStore, people: PeopleSearchStore, query: String = "",
         onBack: @escaping () -> Void = {}, onDone: @escaping () -> Void = {}) {
        _friends = State(initialValue: friends)
        _people = State(initialValue: people)
        _query = State(initialValue: query)
        self.onBack = onBack
        self.onDone = onDone
    }
#endif

    private var isSearching: Bool { PeopleSearchQuery.term(from: query) != nil }
    private var rows: [PersonResult] { isSearching ? people.results : people.suggestions }

    private var announcement: String? {
        guard isSearching, people.phase == .loaded else { return nil }
        return people.results.isEmpty ? "No people match"
            : "\(people.results.count) \(people.results.count == 1 ? "person" : "people")"
    }

    var body: some View {
        VStack(spacing: 0) {
            OnboardingProgressDots(
                current: OnboardingStep.friends.progressPosition ?? 5,
                total: OnboardingProgress.totalSteps,
                leading: { backButton },
                trailing: { OnboardingSkipButton(hint: "Skips finding friends", action: onDone) }
            )

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 0) {
                    headerBlock
                    searchField
                        .padding(.top, Self.searchTopGap)
                    listArea
                        .padding(.top, Self.sectionTopGap)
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
        .task { await people.loadSuggestions() }
        .task(id: query) { await people.search(query) }
        .task(id: announcement) {
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled, let text = announcement {
                AccessibilityNotification.Announcement(text).post()
            }
        }
    }

    // MARK: - Pieces

    private var backButton: some View {
        Button(action: onBack) {
            Image(systemName: "chevron.left")
                .wbType(.title)
                .fontWeight(.semibold)
                .foregroundStyle(Color.wbInk)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Back")
        .accessibilityHint("Returns to city")
    }

    private var headerBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Find your people.")
                .wbType(.largeTitle)
                .foregroundStyle(Color.wbInk)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)

            Text("Wristband is better with the friends you go to shows with.")
                .wbType(.introBody)
                .foregroundStyle(Color.wbInkMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, Self.subtitleTopGap)
        }
        .accessibilityElement(children: .combine)
    }

    private var searchField: some View {
        HStack(spacing: Spacing.xs) {
            Image(systemName: "magnifyingglass")
                .wbType(.headline)
                .foregroundStyle(Color.wbSecondary)
                .accessibilityHidden(true)
            TextField("", text: $query, prompt: Text("Search by name or @username").foregroundStyle(Color.wbSecondary))
                .wbType(.introBody)
                .foregroundStyle(Color.wbInk)
                .focused($isSearchFocused)
                .submitLabel(.search)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityLabel("Search people")
        }
        .padding(.horizontal, Spacing.sm)
        .frame(maxWidth: .infinity, minHeight: Self.searchHeight)
        .background(RoundedRectangle(cornerRadius: Radius.field, style: .continuous).fill(Color.wbFill))
        .overlay {
            if isSearchFocused {
                RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
                    .strokeBorder(Color.wbInk, lineWidth: Self.focusStroke)
            }
        }
    }

    @ViewBuilder
    private var listArea: some View {
        if isSearching, let message = people.errorMessage {
            note(message).accessibilityAddTraits(.updatesFrequently)
        } else if isSearching, people.isEmptyResult {
            note("No people match \u{201C}\(query.trimmingCharacters(in: .whitespacesAndNewlines))\u{201D}.")
        } else if rows.isEmpty {
            // Searching and still loading shows nothing yet; otherwise the hint.
            if !isSearching { note("Search for friends by name or @username.") }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                Text(isSearching ? "Results" : "People in \(people.suggestionsCity ?? "your city")")
                    .wbType(.overline)
                    .textCase(.uppercase)
                    .foregroundStyle(Color.wbSecondary)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, Spacing.xxs)
                LazyVStack(spacing: 0) {
                    ForEach(rows) { person in
                        PersonRow(person: person)
                        if person.id != rows.last?.id {
                            Rectangle().fill(Color.wbHairline).frame(height: 1)
                        }
                    }
                }
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .wbType(.meta)
            .foregroundStyle(Color.wbSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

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
