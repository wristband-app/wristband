//
//  ExploreSuggestionsDropdown.swift
//  wristband
//
//  The suggestions list under the Explore search field (issue #171): up to 5 upcoming events from
//  anywhere, nearest first. An overlay only: `ExploreView` places it over the filter row, so it never
//  changes the height of the top band (the map's top safe-area inset). Tapping a row opens the event.
//

import SwiftUI

// MARK: - ExploreSuggestionsLayout

enum ExploreSuggestionsLayout {

    /// Between the search field's bottom edge and the dropdown.
    static let gap = Spacing.xxs

    /// The tallest the dropdown may be: from `top` down to `Spacing.sm` above the keyboard, never under one row.
    static func maxHeight(top: CGFloat, availableHeight: CGFloat, keyboardLift: CGFloat) -> CGFloat {
        max(Spacing.touchTarget, availableHeight - keyboardLift - top - Spacing.sm)
    }
}

// MARK: - ExploreSuggestionsDropdown

struct ExploreSuggestionsDropdown: View {

    let suggestions: ExploreSuggestions
    let maxHeight: CGFloat
    let onSelect: (UUID) -> Void

    @ScaledMetric(relativeTo: .body) private var thumbnailSide: CGFloat = 40
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var lineLimit: Int { dynamicTypeSize.isAccessibilitySize ? 2 : 1 }

    var body: some View {
        // Hugs short content; longer content scrolls inside the height cap.
        ViewThatFits(in: .vertical) {
            content
            ScrollView {
                content
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.never)
        }
        .frame(maxHeight: maxHeight)
        .background(
            RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
                .fill(Color.wbPaper)
                .shadow(color: Color.wbInk.opacity(ExploreSearchBar.shadowOpacity), radius: ExploreSearchBar.shadowRadius, y: ExploreSearchBar.shadowY)
        )
        .clipShape(RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Suggestions")
    }

    @ViewBuilder
    private var content: some View {
        VStack(spacing: 0) {
            switch suggestions {
            case .hidden:
                EmptyView()
            case .results(let events):
                ForEach(events) { event in
                    if event.id != events.first?.id {
                        Color.wbHairline
                            .frame(height: 1)
                            .padding(.leading, Spacing.sm + thumbnailSide + Spacing.sm)
                    }
                    row(event)
                }
            case .noMatches(let term):
                Text("No events match “\(term)”")
                    .wbType(.body)
                    .foregroundStyle(Color.wbSecondary)
                    .frame(maxWidth: .infinity, minHeight: Spacing.touchTarget, alignment: .leading)
                    .padding(.horizontal, Spacing.sm)
            }
        }
        .padding(.vertical, Spacing.xxs)
    }

    private func row(_ event: ExploreEvent) -> some View {
        Button { onSelect(event.id) } label: {
            HStack(spacing: Spacing.sm) {
                ExplorePosterBackground()
                    .overlay {
                        if let url = event.pinImageURL {
                            AsyncImage(url: url) { phase in
                                phase.image?.resizable().scaledToFill()
                            }
                        }
                    }
                    .frame(width: thumbnailSide, height: thumbnailSide)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.row, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(event.name)
                        .wbType(.headline)
                        .foregroundStyle(Color.wbInk)
                    Text(event.suggestionSubtitle())
                        .wbType(.meta)
                        .foregroundStyle(Color.wbSecondary)
                }
                .lineLimit(lineLimit)
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Spacing.sm)
            .padding(.vertical, Spacing.xs)
            .frame(minHeight: Spacing.touchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(event.suggestionAccessibilityLabel())
        .accessibilityHint("Shows it on the map")
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Previews

#if DEBUG
private struct SuggestionsPreviewHost: View {
    let suggestions: ExploreSuggestions
    var maxHeight: CGFloat = 400

    var body: some View {
        ExploreSuggestionsDropdown(suggestions: suggestions, maxHeight: maxHeight, onSelect: { _ in })
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.xl)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(Color.wbFill)
    }
}

private let previewResults = Array(ExploreFixtures.events.prefix(3))

#Preview("Suggestions · results") {
    SuggestionsPreviewHost(suggestions: .results(previewResults))
}

#Preview("Suggestions · 5 results, long name") {
    SuggestionsPreviewHost(suggestions: .results(
        [ExploreEvent(
            id: UUID(), name: "The Extraordinarily Long Named Touring Orchestra and Friends", category: .concert,
            venueName: "Rogers Place", venueCity: "Edmonton", latitude: 53.5, longitude: -113.5,
            startsAt: ExploreFixtures.nightFever.startsAt
        )] + ExploreFixtures.events.prefix(4)
    ))
}

#Preview("Suggestions · no match") {
    SuggestionsPreviewHost(suggestions: .noMatches("zzz"))
}

#Preview("Suggestions · AX5 (scrolls)") {
    SuggestionsPreviewHost(suggestions: .results(Array(ExploreFixtures.events.prefix(5))), maxHeight: 360)
        .environment(\.dynamicTypeSize, .accessibility5)
}
#endif
