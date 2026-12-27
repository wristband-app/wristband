//
//  ExploreFilterRow.swift
//  wristband
//
//  The two filter buttons under the Explore search bar (issue #170): Dates (opens the calendar sheet)
//  and Type (a multi-select menu). Floating over the map, they sit in the same top band as the search
//  bar. Source: docs/design/explore/V6Explore.dc.html chip look, moved out of the sheet by user decision.
//
//  HEIGHT INVARIANT: the top band (search bar + this row) is the map's top safe-area inset, so its
//  height must be identical in every state and for every label, at a given text size. Any change moves
//  the map. That is why the label is one type token whether or not the filter is narrowed, is a single
//  line that truncates and never wraps, has a fixed minimum height, and the row is capped at AX2.
//

import SwiftUI

struct ExploreFilterRow: View {

    let viewModel: ExploreViewModel
    let onOpenDates: () -> Void

    /// Beyond this the band would eat the map; labels truncate and the Large Content Viewer shows them whole.
    static let largestTextSize = DynamicTypeSize.accessibility2

    var body: some View {
        HStack(spacing: Spacing.xs) {
            forYouButton
            dateButton
            typeMenu
            Spacer(minLength: 0)
        }
        .dynamicTypeSize(...Self.largestTextSize)
        .sensoryFeedback(Haptics.selection(), trigger: viewModel.filters.filterSelection)
        .sensoryFeedback(Haptics.selection(), trigger: viewModel.forYouOnly)
    }

    private var forYouButton: some View {
        let isActive = viewModel.isFilteringForYou
        return Button { viewModel.toggleForYouOnly() } label: {
            ExploreChipLabel(
                title: "For you", systemImage: "sparkles", showsChevron: false,
                isSelected: isActive, floats: true
            )
        }
        .buttonStyle(.plain)
        .layoutPriority(1)
        .accessibilityShowsLargeContentViewer { Label("For you", systemImage: "sparkles") }
        .accessibilityLabel("For you")
        .accessibilityValue(isActive ? "On" : "Off")
        .accessibilityHint("Filters the map and list to artists you follow and genres you like")
    }

    private var dateButton: some View {
        let label = viewModel.dateLabel
        return Button(action: onOpenDates) {
            ExploreChipLabel(
                title: label, systemImage: "calendar", showsChevron: true,
                isSelected: viewModel.filters.dates != nil, floats: true
            )
        }
        .buttonStyle(.plain)
        .layoutPriority(1)
        .accessibilityShowsLargeContentViewer { Label(label, systemImage: "calendar") }
        .accessibilityLabel("Dates")
        .accessibilityValue(viewModel.dateAccessibilityValue)
        .accessibilityHint("Opens a calendar")
    }

    /// The chosen types, or "All types", plus ", free only" when Free is on.
    private var typeAccessibilityValue: String {
        let filters = viewModel.filters
        let types = filters.categories.isEmpty ? "All types" : EventCategory.typeFilters.filter(filters.categories.contains).map(\.pluralTitle).joined(separator: ", ")
        return filters.freeOnly ? "\(types), free only" : types
    }

    private var typeMenu: some View {
        let categories = viewModel.filters.categories
        let freeOnly = viewModel.filters.freeOnly
        let title = "Type: \(viewModel.typeLabel)"
        return Menu {
            Toggle("All types", isOn: Binding(get: { categories.isEmpty && !freeOnly }, set: { if $0 { viewModel.clearCategories() } }))
                .menuActionDismissBehavior(.disabled)
            Divider()
            ForEach(EventCategory.typeFilters, id: \.self) { category in
                Toggle(category.pluralTitle, isOn: Binding(
                    get: { categories.contains(category) }, set: { _ in viewModel.toggleCategory(category) }
                ))
                .menuActionDismissBehavior(.disabled)
            }
            Divider()
            Toggle("Free only", isOn: Binding(get: { freeOnly }, set: { _ in viewModel.toggleFreeOnly() }))
                .menuActionDismissBehavior(.disabled)
        } label: {
            ExploreChipLabel(title: title, systemImage: nil, showsChevron: true, isSelected: !categories.isEmpty || freeOnly, floats: true)
        }
        .accessibilityShowsLargeContentViewer { Text(title) }
        .accessibilityLabel("Event type")
        .accessibilityValue(typeAccessibilityValue)
    }
}

// MARK: - ExploreChipLabel

/// The pill look: 36pt visual inside a 44pt hit area, one line. Narrowed is ink, otherwise fill (or paper with
/// the search bar's shadow when `floats`, over the map). The type token is the same in both states so the
/// height never depends on them.
struct ExploreChipLabel: View {

    let title: String
    let systemImage: String?
    let showsChevron: Bool
    let isSelected: Bool
    var floats = false

    private static let iconSpacing = Spacing.xxs
    // Same soft shadow as the EventPin label (ink 0.18 / r3 / y2).
    static let floatShadowOpacity = 0.18
    static let floatShadowRadius: CGFloat = 3
    static let floatShadowY: CGFloat = 2

    var body: some View {
        HStack(spacing: Self.iconSpacing) {
            if let systemImage { Image(systemName: systemImage).accessibilityHidden(true) }
            Text(title).lineLimit(1)
            if showsChevron { Image(systemName: "chevron.down").accessibilityHidden(true) }
        }
        .wbType(.pillLabel)
        .foregroundStyle(isSelected ? Color.wbPaper : Color.wbInk)
        .padding(.horizontal, Spacing.sm)
        .frame(minHeight: WBPillButtonStyle.visualHeight)
        .background(
            RoundedRectangle(cornerRadius: Radius.chip, style: .continuous)
                .fill(fill)
                .shadow(
                    color: Color.wbInk.opacity(floats && !isSelected ? Self.floatShadowOpacity : 0),
                    radius: Self.floatShadowRadius, y: Self.floatShadowY
                )
        )
        .padding(.vertical, (WBPillButtonStyle.hitAreaHeight - WBPillButtonStyle.visualHeight) / 2)
        .contentShape(Rectangle())
    }

    private var fill: Color {
        if isSelected { return .wbInk }
        return floats ? .wbPaper : .wbFill
    }
}

// MARK: - Previews

#if DEBUG
@MainActor
func exploreFilterPreviewModel(_ configure: (ExploreViewModel) -> Void = { _ in }) -> ExploreViewModel {
    let model = ExploreViewModel(
        repository: PreviewExploreRepository(result: .success(ExploreFixtures.events)),
        geocode: { _ in nil }, makeLocationSession: { nil }, userLocation: { nil },
        locationAccess: { .allowed }
    )
    configure(model)
    return model
}

private struct FilterRowStates: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            ExploreFilterRow(viewModel: exploreFilterPreviewModel(), onOpenDates: {})
            ExploreFilterRow(viewModel: exploreFilterPreviewModel {
                $0.setDates($0.weekendRange)
                $0.toggleCategory(.concert)
                $0.toggleCategory(.club)
                $0.toggleFreeOnly()
            }, onOpenDates: {})
            ExploreFilterRow(viewModel: exploreFilterPreviewModel {
                $0.setDates(ExploreDateRange($0.today, $0.today.adding(days: 40, calendar: $0.calendar) ?? $0.today))
                $0.toggleCategory(.concert)
                $0.toggleCategory(.festival)
                $0.toggleCategory(.club)
            }, onOpenDates: {})
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.md)
        .background(Color.wbFill)
    }
}

#Preview("Filter row · default") {
    ExploreFilterRow(viewModel: exploreFilterPreviewModel(), onOpenDates: {})
        .padding(.horizontal, Spacing.lg)
        .background(Color.wbFill)
}

#Preview("Filter row · all states, same height") {
    FilterRowStates()
}

#Preview("Filter row · AX5 (capped at AX2)") {
    FilterRowStates()
        .environment(\.dynamicTypeSize, .accessibility5)
}
#endif
