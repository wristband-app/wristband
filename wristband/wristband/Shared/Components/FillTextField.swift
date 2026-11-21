//
//  FillTextField.swift
//  wristband
//
//  F9-02b: Fill-background text field with the Ink inset outline, without a prefix.
//  Box matches V4Photo.dc.html (name field): 52 high, radius 12, #F4F4F7, inset 1.5 Ink,
//  17/600, 14 horizontal padding.
//

import SwiftUI

struct FillTextField: View {

    @Binding var text: String
    /// VoiceOver label (the field shows no visible placeholder).
    let label: String
    let hint: String
    var isFocused: FocusState<Bool>.Binding?

    var body: some View {
        TextField("", text: $text)
            .wbType(.fieldInput)
            .foregroundStyle(Color.wbInk)
            .trackingFocus(isFocused)
            .accessibilityLabel(label)
            .accessibilityHint(hint)
            .padding(.horizontal, 14) // V4Photo: padding 0 14px
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading) // grows at AX sizes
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

private extension View {
    /// Applies focus tracking only when the caller supplied a binding.
    @ViewBuilder
    func trackingFocus(_ binding: FocusState<Bool>.Binding?) -> some View {
        if let binding { focused(binding) } else { self }
    }
}

#Preview("FillTextField — filled") {
    @Previewable @State var text = "Jordan"
    FillTextField(text: $text, label: "Name", hint: "Optional.")
        .padding(Spacing.lg)
        .background(Color.wbPaper)
}

#Preview("FillTextField — AX5") {
    @Previewable @State var text = "Jordan Antonio"
    FillTextField(text: $text, label: "Name", hint: "Optional.")
        .padding(Spacing.lg)
        .background(Color.wbPaper)
        .environment(\.dynamicTypeSize, .accessibility5)
}
