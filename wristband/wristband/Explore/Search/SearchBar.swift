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
    var prompt: LocalizedStringKey = "Artists, shows, venues"
    var searchLabel: LocalizedStringKey = "Search artists, shows, venues"
    /// Over the map the field floats on a shadow; on a plain page it is a flat Fill field.
    var floats = true

    @ScaledMetric(relativeTo: .body) private var height: CGFloat = SearchBar.baseHeight
    @ScaledMetric(relativeTo: .body) private var clearIconSide: CGFloat = 20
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
    /// The × icon's trailing edge to the field's trailing edge: the reference's 8 pt label padding plus (32 - 20) / 2.
    static let clearTrailingInset: CGFloat = 14

    /// How far the 44 pt × button reaches past the field's trailing padding, so the icon sits `clearTrailingInset`
    /// from the edge. 6 at the 20 pt icon.
    static func clearButtonOverhang(iconSide: CGFloat) -> CGFloat {
        (Spacing.touchTarget - iconSide) / 2 - (clearTrailingInset - Spacing.xs)
    }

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
            TextField("", text: $query, prompt: Text(prompt).foregroundStyle(Color.wbSecondary))
                .wbType(.noteBody)
                .foregroundStyle(Color.wbInk)
                .focused(isFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .onSubmit(onSubmit)
                .accessibilityLabel(Text(searchLabel))
                .accessibilityAddTraits(.isSearchField)
            if !query.isEmpty {
                Button(action: onClear) {
                    Image(systemName: "xmark.circle.fill")
                        .resizable()
                        .scaledToFit()
                        .frame(width: clearIconSide, height: clearIconSide)
                        .foregroundStyle(Color.wbSecondary)
                        .frame(minWidth: Spacing.touchTarget, minHeight: Spacing.touchTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Clear search")
                // The bar's height must be the same with and without text. The negative padding keeps the 44 pt
                // target out of the layout height (and the icon at the field's edge).
                .padding(.vertical, -Spacing.xs)
                .padding(.trailing, -Self.clearButtonOverhang(iconSide: clearIconSide))
            }
        }
        .padding(.leading, Spacing.sm)
        .padding(.trailing, Spacing.xs)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Radius.hero, style: .continuous)
                .fill(floats ? Color.wbPaper : Color.wbFill)
                .shadow(color: Color.wbInk.opacity(floats ? Self.shadowOpacity : 0), radius: Self.shadowRadius, y: Self.shadowY)
                .shadow(color: Color.wbInk.opacity(floats ? Self.contactShadowOpacity : 0), radius: Self.contactShadowRadius, y: Self.contactShadowY)
        )
    }
}

#if DEBUG
/// Owns the focus state a `SearchBar` needs. The bar knows nothing about view models, so this is just a field.
struct SearchBarPreviewHost: View {
    @State var query = ""
    var showsCancel = false
    @FocusState private var isFocused: Bool

    var body: some View {
        SearchBar(
            query: $query, isFocused: $isFocused, showsCancel: showsCancel,
            onSubmit: { isFocused = false }, onCancel: { query = ""; isFocused = false },
            onClear: { query = ""; isFocused = true }
        )
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.xl)
        .background(Color.wbFill)
    }
}

#Preview("SearchBar · idle") { SearchBarPreviewHost() }
#Preview("SearchBar · suggest") { SearchBarPreviewHost(showsCancel: true) }
#Preview("SearchBar · typing") { SearchBarPreviewHost(query: "dan", showsCancel: true) }
#Preview("SearchBar · typing · AX5") {
    SearchBarPreviewHost(query: "dan", showsCancel: true)
        .environment(\.dynamicTypeSize, .accessibility5)
}
#endif
