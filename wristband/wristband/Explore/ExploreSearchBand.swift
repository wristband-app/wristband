//
//  ExploreSearchBand.swift
//  wristband
//
//  The top band of Explore: the search bar over the Dates / Type row. The row is hidden (not removed) while
//  a search mode is active, so the band's height, the map's top safe-area inset, is the same in every mode.
//

import SwiftUI

struct ExploreSearchBand: View {

    let viewModel: ExploreViewModel
    var isFocused: FocusState<Bool>.Binding
    let onSubmit: () -> Void
    let onOpenDates: () -> Void
    var onFieldFrameChange: (CGRect) -> Void = { _ in }

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride

    private var reduceMotion: Bool { systemReduceMotion || reduceMotionOverride }

    var body: some View {
        @Bindable var search = viewModel.search
        VStack(spacing: Spacing.xs) {
            SearchBar(
                query: $search.query, isFocused: isFocused, showsCancel: search.showsCancel,
                onSubmit: onSubmit, onCancel: { viewModel.cancelSearch() },
                onClear: {
                    search.clear()
                    isFocused.wrappedValue = true
                },
                onFieldFrameChange: onFieldFrameChange
            )
            ExploreFilterRow(viewModel: viewModel, onOpenDates: onOpenDates)
                .opacity(search.hidesFilterRow ? 0 : 1)
                .allowsHitTesting(!search.hidesFilterRow)
                .accessibilityHidden(search.hidesFilterRow)
                .animation(Motion.resolved(Motion.standard, reduceMotion: reduceMotion), value: search.hidesFilterRow)
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.xs)
    }
}

#if DEBUG
/// Hosts the band with its own focus state, mirrored to the search view model like `ExploreView` does.
struct ExploreSearchBandPreviewHost: View {
    let viewModel: ExploreViewModel
    @FocusState private var isFocused: Bool

    var body: some View {
        ExploreSearchBand(viewModel: viewModel, isFocused: $isFocused, onSubmit: { isFocused = false }, onOpenDates: {})
            .onChange(of: isFocused) { _, focused in viewModel.search.isFieldFocused = focused }
            .onChange(of: viewModel.search.isFieldFocused) { _, focused in if isFocused != focused { isFocused = focused } }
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
