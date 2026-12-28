//
//  SearchSuggestCard.swift
//  wristband
//
//  What the focused, empty search field shows (design/v7/search/V7SearchSuggest.dc.html): quick chips that set
//  an Explore filter, the SUGGESTED ARTISTS rail and the last three recent searches. A card over the map, so
//  the map stays visible below it.
//

import SwiftUI

struct SearchSuggestCard: View {

    let search: SearchViewModel
    let weekendAvailable: Bool
    let maxHeight: CGFloat
    let onChip: (SearchQuickFilter) -> Void
    let onPickArtist: (ArtistRef) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        SearchCard(maxHeight: maxHeight) {
            VStack(alignment: .leading, spacing: 0) {
                chips
                suggestedArtists
                recents
            }
            .padding(.bottom, Spacing.xs)
        }
        .accessibilityLabel("Search suggestions")
        .task { await search.loadSuggestedArtists() }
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
        .padding(.top, Spacing.xs)
    }

    // MARK: Suggested artists

    @ViewBuilder
    private var suggestedArtists: some View {
        // Nothing to suggest, or the request failed: the section is hidden, not an error.
        let isLoading = search.suggestedState == .idle || search.suggestedState == .loading
        if isLoading || !search.suggested.isEmpty {
            header("Suggested artists", trailing: "From your wristbands")
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: Spacing.sm) {
                    if isLoading && search.suggested.isEmpty {
                        ForEach(0..<4, id: \.self) { _ in SuggestedArtistPlaceholder() }
                            .accessibilityHidden(true)
                    } else {
                        ForEach(search.suggested) { suggestion in
                            SuggestedArtistItem(suggestion: suggestion) { onPickArtist(suggestion.artist) }
                        }
                    }
                }
                .padding(.horizontal, Spacing.md)
                .padding(.bottom, Spacing.xxs)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.never)
            .accessibilityLabel(isLoading && search.suggested.isEmpty ? "Loading suggestions" : "Suggested artists")
        }
    }

    // MARK: Recents

    @ViewBuilder
    private var recents: some View {
        let rows = search.recentRows
        if !rows.isEmpty {
            header("Recent", clear: { search.clearRecents() })
            VStack(spacing: 0) {
                ForEach(rows, id: \.self) { term in
                    Button { search.useRecent(term) } label: {
                        HStack(spacing: Spacing.sm) {
                            Image(systemName: "clock").foregroundStyle(Color.wbSecondary)
                            Text(term)
                                .wbType(.introBody)
                                .foregroundStyle(Color.wbInk)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "arrow.up.left").foregroundStyle(Color.wbSecondary)
                        }
                        .frame(minHeight: Spacing.touchTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(term)
                    .accessibilityHint("Puts this search back in the field")
                    .accessibilityAddTraits(.isButton)
                }
            }
            .padding(.horizontal, Spacing.md)
            .padding(.bottom, Spacing.xs)
        }
    }

    private func header(_ title: String, trailing: String? = nil, clear: (() -> Void)? = nil) -> some View {
        // Side by side the section title breaks mid-word at accessibility sizes, so the two stack.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        return layout {
            Text(title)
                .wbType(.controlLabel)
                .textCase(.uppercase)
                .foregroundStyle(Color.wbSecondary)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Spacing.xs)
            if let trailing {
                Text(trailing).wbType(.caption).foregroundStyle(Color.wbSecondary)
            }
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
        .padding(.horizontal, Spacing.md)
        .padding(.top, Spacing.md)
        .padding(.bottom, Spacing.xs)
    }
}

// MARK: - Rail item

private struct SuggestedArtistItem: View {

    let suggestion: SuggestedArtist
    let onPick: () -> Void

    @ScaledMetric(relativeTo: .footnote) private var itemWidth: CGFloat = 72
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    // V7SearchSuggest: 64 pt photo (fixed; the text scales, the photo doesn't).
    static let photoDiameter: CGFloat = 64

    var body: some View {
        let artist = suggestion.artist
        Button(action: onPick) {
            VStack(spacing: Spacing.xxs) {
                AvatarView(
                    url: artist.thumbURL ?? artist.imageURL, initial: artist.name.first.map { String($0) } ?? "?",
                    seed: artist.id, diameter: Self.photoDiameter, type: .artistMonogram
                )
                .overlay(alignment: .bottomTrailing) { if artist.onTour { SuggestedArtistLiveBadge() } }
                VStack(spacing: 0) {
                    Text(artist.name)
                        .wbType(.artistLabel)
                        .foregroundStyle(Color.wbInk)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                    Text(suggestion.reasonText)
                        .wbType(.rowVenue)
                        .foregroundStyle(Color.wbSecondary)
                        .lineLimit(1)
                }
                .multilineTextAlignment(.center)
                .frame(width: itemWidth)
            }
            .frame(width: itemWidth)
            .contentShape(Rectangle())
        }
        .buttonStyle(.wbPress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(suggestion.accessibilityLabel)
        .accessibilityHint("Shows their dates")
        .accessibilityAddTraits(.isButton)
    }
}

/// White on the darker orange (5.44:1), not on `wbOrange` (4.15:1), so the small label passes AA.
struct SuggestedArtistLiveBadge: View {

    /// Capped at `.large`: at the avatar's own `.xxxLarge` cap the badge still covered the monogram (slice 5 screenshots).
    static let largestTextSize = DynamicTypeSize.large
    // V7SearchSuggest LIVE badge: a 2 pt paper ring, nudged 2 pt past the photo's edge.
    private static let ringWidth: CGFloat = 2
    private static let offset: CGFloat = 2

    var body: some View {
        Text("LIVE")
            .wbType(.clusterCount)
            .foregroundStyle(Color.wbPaper)
            .dynamicTypeSize(...Self.largestTextSize)
            .padding(.horizontal, Spacing.xxs)
            .background(Capsule().fill(Color.wbOrangeText))
            .overlay(Capsule().strokeBorder(Color.wbPaper, lineWidth: Self.ringWidth))
            .offset(x: Self.offset)
            .accessibilityHidden(true)
    }
}

private struct SuggestedArtistPlaceholder: View {

    @ScaledMetric(relativeTo: .footnote) private var itemWidth: CGFloat = 72
    private static let nameBarWidthShare: CGFloat = 0.8
    private static let reasonBarWidthShare: CGFloat = 0.5
    private static let nameBarHeight: CGFloat = 12
    private static let reasonBarHeight: CGFloat = 8

    var body: some View {
        VStack(spacing: Spacing.xs) {
            Circle().fill(Color.wbFill).frame(width: SuggestedArtistItem.photoDiameter, height: SuggestedArtistItem.photoDiameter)
            Capsule().fill(Color.wbFill).frame(width: itemWidth * Self.nameBarWidthShare, height: Self.nameBarHeight)
            Capsule().fill(Color.wbFill).frame(width: itemWidth * Self.reasonBarWidthShare, height: Self.reasonBarHeight)
        }
        .frame(width: itemWidth)
        .wbSkeletonPulse()
    }
}

// MARK: - Previews

#if DEBUG
private struct SuggestCardPreviewHost: View {
    let search: SearchViewModel
    var weekendAvailable = true

    var body: some View {
        SearchSuggestCard(search: search, weekendAvailable: weekendAvailable, maxHeight: SearchCardLayout.cap, onChip: { _ in }, onPickArtist: { _ in })
            .padding(.horizontal, SearchCardLayout.sideInset)
            .padding(.top, Spacing.xl)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(Color.wbFill)
    }
}

#Preview("Suggest card · reference") {
    SuggestCardPreviewHost(search: SearchFixtures.previewSearch(focused: true))
}

#Preview("Suggest card · loading") {
    SuggestCardPreviewHost(search: SearchFixtures.previewSearch(focused: true, repository: HangingSearchRepository(), recents: false))
}

#Preview("Suggest card · no recents") {
    SuggestCardPreviewHost(search: SearchFixtures.previewSearch(focused: true, recents: false))
}

#Preview("Suggest card · artists failed") {
    SuggestCardPreviewHost(search: SearchFixtures.previewSearch(focused: true, repository: FailingSearchRepository()))
}

#Preview("Suggest card · AX3") {
    SuggestCardPreviewHost(search: SearchFixtures.previewSearch(focused: true))
        .environment(\.dynamicTypeSize, .accessibility3)
}
#endif
