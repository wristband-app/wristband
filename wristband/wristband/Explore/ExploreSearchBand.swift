//
//  ExploreSearchBand.swift
//  wristband
//
//  The top band of Explore: the search bar over the Dates / Type row. The row is hidden (not removed) while
//  a search mode is active, so the band's height, the map's top safe-area inset, is the same in every mode.
//  The band also mirrors the field's `@FocusState` with `SearchViewModel.isFieldFocused`, so every host
//  (Explore and the previews) gets the cards without its own sync.
//

import SwiftUI

struct ExploreSearchBand: View {

    let viewModel: ExploreViewModel
    var isFocused: FocusState<Bool>.Binding
    let onOpenDates: () -> Void

    /// The band's vertical padding. The cards hang `SearchCardLayout.gap` below the bar, so they use it too.
    static let verticalPadding = Spacing.xs

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride

    private var reduceMotion: Bool { systemReduceMotion || reduceMotionOverride }

    var body: some View {
        @Bindable var search = viewModel.search
        VStack(spacing: Spacing.xs) {
            SearchBar(
                query: $search.query, isFocused: isFocused, showsCancel: search.showsCancel,
                onSubmit: { search.submit() }, onCancel: { viewModel.cancelSearch() },
                onClear: {
                    search.clear()
                    isFocused.wrappedValue = true
                }
            )
            ExploreFilterRow(viewModel: viewModel, onOpenDates: onOpenDates)
                .opacity(search.hidesFilterRow ? 0 : 1)
                .allowsHitTesting(!search.hidesFilterRow)
                .accessibilityHidden(search.hidesFilterRow)
                .animation(Motion.resolved(Motion.standard, reduceMotion: reduceMotion), value: search.hidesFilterRow)
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Self.verticalPadding)
        .onChange(of: isFocused.wrappedValue) { _, focused in search.isFieldFocused = focused }
        .onChange(of: search.isFieldFocused) { _, focused in
            if isFocused.wrappedValue != focused { isFocused.wrappedValue = focused }
        }
    }
}

#if DEBUG
/// Hosts the band with its own focus state; the band mirrors it to the search view model.
struct ExploreSearchBandPreviewHost: View {
    let viewModel: ExploreViewModel
    @FocusState private var isFocused: Bool

    var body: some View {
        ExploreSearchBand(viewModel: viewModel, isFocused: $isFocused, onOpenDates: {})
            .background(Color.wbFill)
    }
}

#Preview("Band · idle") {
    ExploreSearchBandPreviewHost(viewModel: exploreFilterPreviewModel())
}

#Preview("Band · typing") {
    ExploreSearchBandPreviewHost(viewModel: exploreFilterPreviewModel {
        $0.search.isFieldFocused = true
        $0.search.query = "dan"
    })
}

#Preview("Band · results") {
    ExploreSearchBandPreviewHost(viewModel: exploreFilterPreviewModel { $0.search.pickArtist(SearchFixtures.danielCaesar) })
}

#Preview("Band · typing · AX3") {
    ExploreSearchBandPreviewHost(viewModel: exploreFilterPreviewModel {
        $0.search.isFieldFocused = true
        $0.search.query = "dan"
    })
    .environment(\.dynamicTypeSize, .accessibility3)
}
#endif
