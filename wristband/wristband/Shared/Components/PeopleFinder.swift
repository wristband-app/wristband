//
//  PeopleFinder.swift
//  wristband
//
//  Search for people by name or @username, with suggestions from your city until you type.
//  Shared by onboarding and "Find friends". Needs `FriendsStore` in the environment.
//

import SwiftUI

struct PeopleFinder: View {

    @State private var people: PeopleSearchStore
    @State private var query: String
    /// When set, a row opens the person's profile.
    private let onOpen: ((FriendRef) -> Void)?

    init(people: PeopleSearchStore? = nil, query: String = "", onOpen: ((FriendRef) -> Void)? = nil) {
        _people = State(initialValue: people ?? PeopleSearchStore())
        _query = State(initialValue: query)
        self.onOpen = onOpen
    }

    private var isSearching: Bool { PeopleSearchQuery.term(from: query) != nil }
    private var rows: [PersonResult] { isSearching ? people.results : people.suggestions }

    private var announcement: String? {
        guard isSearching, people.phase == .loaded else { return nil }
        return people.results.isEmpty ? "No people match"
            : "\(people.results.count) \(people.results.count == 1 ? "person" : "people")"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xl) {
            WBSearchField(text: $query, prompt: "Search by name or @username", label: "Search people")
            listArea
        }
        .wbAnimation(Motion.standard, value: rows.map(\.id))
        .task { await people.loadSuggestions() }
        .task(id: query) { await people.search(query) }
        .task(id: announcement) {
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled, let text = announcement {
                AccessibilityNotification.Announcement(text).post()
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
                    .wbType(.title)
                    .foregroundStyle(Color.wbInk)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, Spacing.xxs)
                LazyVStack(spacing: 0) {
                    ForEach(rows) { person in
                        PersonRow(person: person, onOpen: onOpen.map { open in { open(person.friendRef) } })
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
}

#if DEBUG
#Preview("PeopleFinder") {
    ScrollView {
        PeopleFinder(people: PeopleSearchStore(searcher: PreviewPeopleSearch(), debounce: .zero,
                                               currentUserID: { PreviewFollowsClient.me }))
            .padding(Spacing.lg)
    }
    .environment(FriendsStore(reader: PreviewFollowsClient(), writer: PreviewFollowsClient(),
                              currentUserID: { PreviewFollowsClient.me }))
}
#endif
