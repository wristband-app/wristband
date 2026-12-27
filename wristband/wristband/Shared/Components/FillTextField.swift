//
//  FillTextField.swift
//  wristband
//
//  Plain text field and the capsule box shared by every field (design/v8/Account.dc.html).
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
            .wbFieldBox(outline: .wbInk)
    }
}

extension View {
    /// The 56pt capsule every text field sits in. `outline` marks focus or an error.
    func wbFieldBox(outline: Color) -> some View {
        padding(.horizontal, Spacing.lg)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .background(Color.wbFill, in: .rect(cornerRadius: Radius.sheet, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.sheet, style: .continuous).strokeBorder(outline, lineWidth: 1.5)
            }
            .wbAnimation(Motion.standard, value: outline)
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
