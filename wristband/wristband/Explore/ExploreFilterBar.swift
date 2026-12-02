//
//  ExploreFilterBar.swift
//  wristband
//
//  The filter chip row in the Explore panel (issue #155): All, a date menu and the multi-select
//  type chips. Source: docs/design/explore/V6Explore.dc.html chip row.
//

import SwiftUI

struct ExploreFilterBar: View {

    let viewModel: ExploreViewModel

    // V6Explore chip row: 12 top / 4 bottom, 16 sides. Each chip carries 4pt above and below it
    // for the 44pt hit area, so the row adds 8 on top.
    private static let rowTopPadding = Spacing.xs

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.xs) {
                allChip
                dateMenu
                ForEach(EventCategory.filterChips, id: \.self) { category in
                    ExploreChip(
                        title: category.chipTitle,
                        isSelected: viewModel.filters.categories.contains(category)
                    ) { viewModel.toggleCategory(category) }
                }
            }
            .padding(.horizontal, Spacing.md)
            .padding(.top, Self.rowTopPadding)
        }
        .sensoryFeedback(Haptics.selection(), trigger: viewModel.filters.chipSelection)
    }

    private var allChip: some View {
        ExploreChip(
            title: "All", systemImage: "slider.horizontal.3",
            isSelected: viewModel.filters.categories.isEmpty
        ) { viewModel.clearCategories() }
            .accessibilityLabel("All types")
    }

    private var dateMenu: some View {
        let window = viewModel.filters.dateWindow
        return Menu {
            Picker("Date", selection: Binding(get: { window }, set: { viewModel.setDateWindow($0) })) {
                ForEach(ExploreDateWindow.allCases, id: \.self) { Text($0.title) }
            }
        } label: {
            ExploreChipLabel(title: window.title, systemImage: nil, showsChevron: true, isSelected: window != .any)
        }
        .accessibilityLabel("Date")
        .accessibilityValue(window.title)
    }
}

// MARK: - ExploreChip

private struct ExploreChip: View {

    let title: String
    var systemImage: String?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ExploreChipLabel(title: title, systemImage: systemImage, showsChevron: false, isSelected: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The chip's look: 36pt visual inside a 44pt hit area. Selected is ink, otherwise fill.
private struct ExploreChipLabel: View {

    let title: String
    let systemImage: String?
    let showsChevron: Bool
    let isSelected: Bool

    private static let iconSpacing = Spacing.xxs

    var body: some View {
        HStack(spacing: Self.iconSpacing) {
            if let systemImage { Image(systemName: systemImage).accessibilityHidden(true) }
            Text(title)
            if showsChevron { Image(systemName: "chevron.down").accessibilityHidden(true) }
        }
        .wbType(isSelected ? .pillLabel : .detailNames)
        .foregroundStyle(isSelected ? Color.wbPaper : Color.wbInk)
        .padding(.horizontal, Spacing.sm)
        .frame(minHeight: WBPillButtonStyle.visualHeight)
        .background(
            RoundedRectangle(cornerRadius: Radius.chip, style: .continuous)
                .fill(isSelected ? Color.wbInk : Color.wbFill)
        )
        .padding(.vertical, (WBPillButtonStyle.hitAreaHeight - WBPillButtonStyle.visualHeight) / 2)
        .contentShape(Rectangle())
    }
}

// MARK: - Previews

#if DEBUG
private func previewModel(_ configure: (ExploreViewModel) -> Void = { _ in }) -> ExploreViewModel {
    let model = ExploreViewModel(
        repository: PreviewExploreRepository(result: .success(ExploreFixtures.events)),
        geocode: { _ in nil }, makeLocationSession: { nil }, userLocation: { nil },
            locationAccess: { .allowed }
    )
    configure(model)
    return model
}

#Preview("Filter bar · none selected") {
    ExploreFilterBar(viewModel: previewModel())
        .background(Color.wbPaper)
}

#Preview("Filter bar · two selected") {
    ExploreFilterBar(viewModel: previewModel {
        $0.toggleCategory(.concert)
        $0.toggleCategory(.club)
        $0.setDateWindow(.thisWeek)
    })
    .background(Color.wbPaper)
}

#Preview("Filter bar · AX5") {
    ExploreFilterBar(viewModel: previewModel())
        .background(Color.wbPaper)
        .environment(\.dynamicTypeSize, .accessibility5)
}
#endif
