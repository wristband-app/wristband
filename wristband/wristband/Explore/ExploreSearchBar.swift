//
//  ExploreSearchBar.swift
//  wristband
//
//  The search field pinned at the top of Explore (V6Explore). Typing filters the events on the map in
//  place; × clears the text and Cancel (while focused) clears it and closes the keyboard. Over the map
//  it sits on paper with a soft shadow.
//

import SwiftUI

struct ExploreSearchBar: View {

    @Binding var text: String
    var isFocused: FocusState<Bool>.Binding
    let onSubmit: () -> Void
    let onCancel: () -> Void
    /// The field's frame in `ExploreView.rootSpace`, so the suggestions can hang under it. Measures only.
    var onFieldFrameChange: (CGRect) -> Void = { _ in }

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride

    // Same soft shadow as the EventPin label (ink 0.18 / r3 / y2).
    static let shadowOpacity = 0.18
    static let shadowRadius: CGFloat = 3
    static let shadowY: CGFloat = 2

    private var reduceMotion: Bool { systemReduceMotion || reduceMotionOverride }

    var body: some View {
        HStack(spacing: Spacing.xs) {
            field
            if isFocused.wrappedValue {
                Button("Cancel", action: onCancel)
                    .wbType(.introBody)
                    .foregroundStyle(Color.wbInk)
                    .fixedSize()
                    .frame(minHeight: Spacing.touchTarget)
                    .transition(.opacity)
            }
        }
        .animation(Motion.resolved(Motion.standard, reduceMotion: reduceMotion), value: isFocused.wrappedValue)
    }

    private var field: some View {
        HStack(spacing: Spacing.xs) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color.wbSecondary)
                .accessibilityHidden(true)
            TextField("", text: $text, prompt: Text("Artists, venues, festivals").foregroundStyle(Color.wbSecondary))
                .wbType(.introBody)
                .foregroundStyle(Color.wbInk)
                .focused(isFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .onSubmit(onSubmit)
                .accessibilityLabel("Search the map")
                .accessibilityHint("Filters events by name, artist or venue")
                .accessibilityAddTraits(.isSearchField)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Color.wbSecondary)
                        .frame(minWidth: Spacing.touchTarget, minHeight: Spacing.touchTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Clear search")
                // The field's height must be the same with and without text: this band is the map's top safe-area
                // inset, so a taller band re-centres the map and the camera change closes the keyboard. The negative
                // padding keeps the 44 pt target out of the layout height (and the icon at the field's edge).
                .padding(.vertical, -Spacing.xs)
                .padding(.trailing, -Spacing.sm)
            }
        }
        .padding(.horizontal, Spacing.sm)
        .padding(.vertical, Spacing.xs)
        .frame(maxWidth: .infinity, minHeight: Spacing.touchTarget, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
                .fill(Color.wbPaper)
                .shadow(color: Color.wbInk.opacity(Self.shadowOpacity), radius: Self.shadowRadius, y: Self.shadowY)
        )
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(ExploreView.rootSpace)) } action: { onFieldFrameChange($0) }
    }
}

#if DEBUG
private struct SearchBarPreviewHost: View {
    @State var text: String
    @FocusState private var isFocused: Bool

    var body: some View {
        ExploreSearchBar(text: $text, isFocused: $isFocused, onSubmit: { isFocused = false }, onCancel: {
            text = ""
            isFocused = false
        })
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.xl)
        .background(Color.wbFill)
    }
}

#Preview("ExploreSearchBar") {
    SearchBarPreviewHost(text: "")
}

#Preview("ExploreSearchBar · text") {
    SearchBarPreviewHost(text: "night")
}

#Preview("ExploreSearchBar · AX5") {
    SearchBarPreviewHost(text: "night")
        .environment(\.dynamicTypeSize, .accessibility5)
}
#endif
