//
//  UsernameField.swift
//  wristband
//
//  Reusable Fill-background text field with a leading `@` prefix and an
//  inset outline that switches between Ink and `wbInputError` (F1-04).
//  Structure mirrors V4Username.dc.html line 29–51:
//    height:52px, border-radius:12px, background:#F4F4F7, padding:0 14px,
//    gap:2px, inset shadow 0 0 0 1.5px (ink or error colour).
//
//  Later screens that need a styled Fill field (Edit profile, Search) can
//  reuse this component by passing `isError: false` and their own binding.
//

import SwiftUI

// MARK: - UsernameField

/// A 52pt Fill-background text field with a leading `@` prefix and a 1.5pt
/// inset outline that switches to `wbInputError` colour when `isError` is `true`.
///
/// The `@` prefix is hidden from VoiceOver; the underlying `TextField` carries
/// its own label and hint (passed by the view that owns this component).
struct UsernameField: View {

    /// The current input text; bound to the view model's `input` property.
    @Binding var text: String
    /// When `true`, the outline switches from Ink to `wbInputError`.
    let isError: Bool
    /// Focus state binding owned by the parent view; enables auto-focus on appear.
    var isFocused: FocusState<Bool>.Binding
    /// VoiceOver hint. Defaults to the username-rules hint used by F1-04.
    var hint: String = "3 to 20 lowercase letters, digits, dots or underscores."

    var body: some View {
        HStack(spacing: 2) { // gap: 2px — V4Username line 29
            Text("@")
                .wbType(.fieldInput)
                .foregroundStyle(Color.wbSecondary)
                .accessibilityHidden(true)

            TextField("", text: $text)
                .wbType(.fieldInput)
                .foregroundStyle(Color.wbInk)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .keyboardType(.asciiCapable)
                .submitLabel(.continue)
                .focused(isFocused)
                .accessibilityLabel("Username")
                .accessibilityHint(hint)
        }
        .padding(.horizontal, 14) // V4Username line 29: padding: 0 14px
        // Full width, fixed 52pt height (V4Username line 29); only grows at accessibility text sizes.
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
                .fill(Color.wbFill)
        )
        .overlay(
            // Inset stroke equivalent of CSS `box-shadow: inset 0 0 0 1.5px color`.
            RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
                .strokeBorder(
                    isError ? Color.wbInputError : Color.wbInk,
                    lineWidth: 1.5
                )
        )
    }
}

// MARK: - Previews

private struct UsernameFieldPreview: View {
    @State private var text = "jordan"
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 16) {
            UsernameField(text: $text, isError: false, isFocused: $focused)
            UsernameField(text: $text, isError: true, isFocused: $focused)
        }
        .padding(20)
        .background(Color.wbPaper)
    }
}

#Preview("UsernameField — default and error") {
    UsernameFieldPreview()
}

#Preview("UsernameField — AX5") {
    UsernameFieldPreview()
        .environment(\.dynamicTypeSize, .accessibility5)
}
