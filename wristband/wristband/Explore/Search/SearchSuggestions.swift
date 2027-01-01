//
//  SearchSuggestions.swift
//  wristband
//
//  What the search card lists before there is enough text to search: suggested artists and the last three
//  searches, in the same rows as the matches, then quick chips that set an Explore filter.
//

import SwiftUI

struct SearchSuggestions: View {

    let search: SearchViewModel
    let weekendAvailable: Bool
    let onChip: (SearchQuickFilter) -> Void
    let onPick: (SearchHit) -> Void

    @ScaledMetric(relativeTo: .body) private var iconSide: CGFloat = SearchHitRow.thumbnailSide

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                suggestedArtists
                recents
                header("On the map")
            }
            .padding(.horizontal, Spacing.md)
            chips
        }
        .padding(.bottom, Spacing.xs)
        .task { await search.loadSuggestedArtists() }
    }

    // MARK: Suggested artists

    @ViewBuilder
    private var suggestedArtists: some View {
        // Nothing to suggest, or the request failed: the section is hidden, not an error.
        let isLoading = search.suggestedState == .idle || search.suggestedState == .loading
        if !search.suggested.isEmpty {
            header("Suggested artists")
            let hits = search.suggested.map(\.hit)
            ForEach(hits) { hit in
                SearchHitRow(hit: hit, query: "", showsSeparator: hit.id != hits.last?.id, onPick: onPick)
            }
        } else if isLoading {
            header("Suggested artists")
            SkeletonRows(count: 3, label: "Loading suggestions")
        }
    }

    // MARK: Recents

    @ViewBuilder
    private var recents: some View {
        let rows = search.recentRows
        if !rows.isEmpty {
            header("Recent", clear: { search.clearRecents() })
            ForEach(rows, id: \.self) { term in
                Button { search.useRecent(term) } label: {
                    HStack(spacing: Spacing.sm) {
                        Image(systemName: "clock")
                            .foregroundStyle(Color.wbSecondary)
                            .frame(width: iconSide, height: iconSide)
                            .background(Color.wbFill, in: .circle)
                        Text(term)
                            .wbType(.introBody)
                            .foregroundStyle(Color.wbInk)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.vertical, Spacing.xs)
                    .frame(minHeight: SearchHitRow.minHeight)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .overlay(alignment: .bottom) { if term != rows.last { Color.wbHairline.frame(height: 1) } }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(term)
                .accessibilityHint("Puts this search back in the field")
                .accessibilityAddTraits(.isButton)
            }
        }
    }

    // MARK: Chips

    private var chips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.xs) {
                ForEach(SearchQuickFilter.allCases.filter { $0 != .thisWeekend || weekendAvailable }) { chip in
                    Button { onChip(chip) } label: {
                        Text(chip.title)
                            .wbType(.detailNames)
                            .foregroundStyle(Color.wbInk)
                            .padding(.horizontal, Spacing.sm)
                            .frame(minHeight: WBPillButtonStyle.visualHeight)
                            .background(Capsule().fill(Color.wbFill))
                            .padding(.vertical, (WBPillButtonStyle.hitAreaHeight - WBPillButtonStyle.visualHeight) / 2)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.wbPress)
                    .accessibilityHint("Filters the map")
                }
            }
            .padding(.horizontal, Spacing.md)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.never)
    }

    private func header(_ title: String, clear: (() -> Void)? = nil) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .wbType(.controlLabel)
                .foregroundStyle(Color.wbSecondary)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Spacing.xs)
            if let clear {
                Button("Clear", action: clear)
                    .wbType(.controlLabel)
                    .foregroundStyle(Color.wbOrangeText)
                    .frame(minHeight: Spacing.touchTarget)
                    // The 44 pt target must not stretch the header row.
                    .padding(.vertical, -Spacing.sm)
                    .accessibilityLabel("Clear recent searches")
            }
        }
        .padding(.top, Spacing.sm)
    }
}

// MARK: - Previews

#if DEBUG
private struct SuggestionsPreviewHost: View {
    let search: SearchViewModel

    var body: some View {
        SearchTypeaheadCard(search: search, maxHeight: SearchCardLayout.accessibilityCap, weekendAvailable: true, onChip: { _ in }, onPick: { _ in })
            .padding(.horizontal, SearchCardLayout.sideInset)
            .padding(.top, Spacing.xl)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(Color.wbFill)
    }
}

#Preview("Suggestions · reference") {
    SuggestionsPreviewHost(search: SearchFixtures.previewSearch(focused: true))
}

#Preview("Suggestions · loading") {
    SuggestionsPreviewHost(search: SearchFixtures.previewSearch(focused: true, repository: HangingSearchRepository(), recents: false))
}

#Preview("Suggestions · artists failed") {
    SuggestionsPreviewHost(search: SearchFixtures.previewSearch(focused: true, repository: FailingSearchRepository()))
}

#Preview("Suggestions · AX3") {
    SuggestionsPreviewHost(search: SearchFixtures.previewSearch(focused: true))
        .environment(\.dynamicTypeSize, .accessibility3)
}
#endif
