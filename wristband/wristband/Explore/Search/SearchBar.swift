//
//  SearchBar.swift
//  wristband
//
//  The F-SEARCH search bar (design/v7/search/SEARCH_SPEC.md §2): a 48 pt paper field with a soft shadow, a
//  clear button when there is text and Cancel whenever a search mode is active. Its height is fixed (scaled
//  with Dynamic Type), so Cancel and the clear button never change it: the bar is part of the map's top
//  safe-area inset, and any change in height re-centres the camera. It knows nothing about the view models.
//

import SwiftUI

struct SearchBar: View {

    @Binding var query: String
    var isFocused: FocusState<Bool>.Binding
    let showsCancel: Bool
    let onSubmit: () -> Void
    let onCancel: () -> Void
    let onClear: () -> Void
    /// The field's frame in `ExploreView.rootSpace`, so the suggestions can hang under it. Measures only.
    var onFieldFrameChange: (CGRect) -> Void = { _ in }

    @ScaledMetric(relativeTo: .body) private var height: CGFloat = SearchBar.baseHeight
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride

    // V7Search bar: 48 pt high; shadow 0 6px 24px ink .14 plus 0 1px 3px ink .08.
    static let baseHeight: CGFloat = 48
    static let shadowOpacity = 0.14
    static let shadowRadius: CGFloat = 24
    static let shadowY: CGFloat = 6
    static let contactShadowOpacity = 0.08
    static let contactShadowRadius: CGFloat = 3
    static let contactShadowY: CGFloat = 1
    /// The wash over the map while the field is focused.
    static let washOpacity = 0.35

    private var reduceMotion: Bool { systemReduceMotion || reduceMotionOverride }

    var body: some View {
        HStack(spacing: Spacing.sm) {
            field
            if showsCancel {
                Button("Cancel", action: onCancel)
                    .wbType(.fieldInput)
                    .foregroundStyle(Color.wbInk)
                    .fixedSize()
                    .frame(minHeight: Spacing.touchTarget)
                    .accessibilityHint("Closes search")
                    .transition(.opacity)
            }
        }
        .frame(height: height)
        .animation(Motion.resolved(Motion.standard, reduceMotion: reduceMotion), value: showsCancel)
    }

    private var field: some View {
        HStack(spacing: Spacing.xs) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color.wbSecondary)
                .accessibilityHidden(true)
            TextField("", text: $query, prompt: Text("Artists, shows, venues").foregroundStyle(Color.wbSecondary))
                .wbType(.noteBody)
                .foregroundStyle(Color.wbInk)
                .focused(isFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .onSubmit(onSubmit)
                .accessibilityLabel("Search artists, shows, venues")
                .accessibilityAddTraits(.isSearchField)
            if !query.isEmpty {
                Button(action: onClear) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Color.wbSecondary)
                        .frame(minWidth: Spacing.touchTarget, minHeight: Spacing.touchTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Clear search")
                // The bar's height must be the same with and without text. The negative padding keeps the 44 pt
                // target out of the layout height (and the icon at the field's edge).
                .padding(.vertical, -Spacing.xs)
                .padding(.trailing, -Spacing.sm)
            }
        }
        .padding(.leading, Spacing.sm)
        .padding(.trailing, Spacing.xs)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Radius.hero, style: .continuous)
                .fill(Color.wbPaper)
                .shadow(color: Color.wbInk.opacity(Self.shadowOpacity), radius: Self.shadowRadius, y: Self.shadowY)
                .shadow(color: Color.wbInk.opacity(Self.contactShadowOpacity), radius: Self.contactShadowRadius, y: Self.contactShadowY)
        )
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(ExploreView.rootSpace)) } action: { onFieldFrameChange($0) }
    }
}

#if DEBUG
/// Owns the focus state a `SearchBar` needs, driven by a `SearchViewModel` like the real band.
struct SearchBarPreviewHost: View {
    let search: SearchViewModel
    @FocusState private var isFocused: Bool

    var body: some View {
        @Bindable var search = search
        SearchBar(
            query: $search.query, isFocused: $isFocused, showsCancel: search.showsCancel,
            onSubmit: { isFocused = false }, onCancel: { search.cancel() },
            onClear: { search.clear(); isFocused = true }
        )
        .onChange(of: isFocused) { _, focused in search.isFieldFocused = focused }
        .onChange(of: search.isFieldFocused) { _, focused in if isFocused != focused { isFocused = focused } }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.xl)
        .background(Color.wbFill)
    }
}

@MainActor
private func previewSearch(focused: Bool = false, query: String = "", picked: ArtistRef? = nil) -> SearchViewModel {
    let search = SearchViewModel()
    if focused { search.isFieldFocused = true }
    search.query = query
    if let picked { search.pickArtist(picked) }
    return search
}

#Preview("SearchBar · idle") { SearchBarPreviewHost(search: previewSearch()) }
#Preview("SearchBar · suggest") { SearchBarPreviewHost(search: previewSearch(focused: true)) }
#Preview("SearchBar · typing") { SearchBarPreviewHost(search: previewSearch(focused: true, query: "dan")) }
#Preview("SearchBar · results") { SearchBarPreviewHost(search: previewSearch(picked: SearchFixtures.danielCaesar)) }
#Preview("SearchBar · typing · AX5") {
    SearchBarPreviewHost(search: previewSearch(focused: true, query: "dan"))
        .environment(\.dynamicTypeSize, .accessibility5)
}
#endif
