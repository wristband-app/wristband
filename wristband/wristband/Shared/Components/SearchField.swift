//
//  SearchField.swift
//  wristband
//
//  Reusable live search field for the search sheet (F2-03).
//  Matches V4Search.dc.html lines 24–26: ink-outlined Fill capsule,
//  44pt minimum height, magnifyingglass leading icon.
//
//  The parent owns `@FocusState` and passes its projected value as `isFocused`
//  so it controls autofocus timing (200ms delay on sheet appear).
//

import SwiftUI

// MARK: - SearchField

/// Ink-outlined Fill text field with a leading magnifying-glass icon.
///
/// Usage:
/// ```swift
/// @FocusState private var fieldFocused: Bool
/// SearchField(
///     text: $query,
///     isFocused: $fieldFocused,
///     placeholder: "Shows, artists, venues, people"
/// ) {
///     Task { await vm.onSubmit() }
/// }
/// ```
struct SearchField: View {

    // MARK: - Inputs

    @Binding var text: String
    var isFocused: FocusState<Bool>.Binding
    var placeholder: String = "Shows, artists, venues, people"
    var onSubmit: () -> Void = {}

    // MARK: - Environment

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    // MARK: - Body

    var body: some View {
        HStack(spacing: Spacing.xs) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color.wbInk)
                .imageScale(.medium)
                .accessibilityHidden(true)

            TextField(placeholder, text: $text)
                .wbType(.fieldInput)
                .foregroundStyle(Color.wbInk)
                .textInputAutocapitalization(.sentences)
                .autocorrectionDisabled(false)
                .keyboardType(.default)
                .submitLabel(.search)
                .focused(isFocused)
                .onSubmit { onSubmit() }
                .accessibilityLabel("Search shows, artists, venues, people")
                .accessibilityHint("Results appear as you type.")
        }
        .padding(.horizontal, Spacing.sm)
        .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? Spacing.xs : 0)
        .frame(maxWidth: .infinity, minHeight: 44)
        .background(
            RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
                .fill(Color.wbFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
                .strokeBorder(Color.wbInk, lineWidth: 1.5)
        )
    }
}

// MARK: - Preview

#Preview("SearchField · focused") {
    @Previewable @State var text = "night fever"
    @Previewable @FocusState var focused: Bool
    SearchField(text: $text, isFocused: $focused)
        .padding(.horizontal, Spacing.lg)
        .padding(.top, Spacing.xl)
        .background(Color.wbPaper)
        .onAppear { focused = true }
}

#Preview("SearchField · unfocused, empty") {
    @Previewable @State var text = ""
    @Previewable @FocusState var focused: Bool
    SearchField(text: $text, isFocused: $focused)
        .padding(.horizontal, Spacing.lg)
        .padding(.top, Spacing.xl)
        .background(Color.wbPaper)
}

#Preview("SearchField · AX5") {
    @Previewable @State var text = "night fever"
    @Previewable @FocusState var focused: Bool
    SearchField(text: $text, isFocused: $focused)
        .padding(.horizontal, Spacing.lg)
        .padding(.top, Spacing.xl)
        .background(Color.wbPaper)
        .environment(\.dynamicTypeSize, .accessibility5)
}
