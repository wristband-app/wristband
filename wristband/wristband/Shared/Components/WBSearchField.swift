//
//  WBSearchField.swift
//  wristband
//
//  The 54pt search capsule (design/v8/Search.dc.html). An ink outline marks focus.
//

import SwiftUI

struct WBSearchField: View {

    @Binding var text: String
    let prompt: String
    /// VoiceOver label, e.g. "Search people".
    let label: String

    private static let height: CGFloat = 54
    private static let focusStroke: CGFloat = 2
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: Spacing.xs) {
            Image(systemName: "magnifyingglass")
                .wbType(.headline)
                .foregroundStyle(isFocused ? Color.wbInk : Color.wbSecondary)
                .accessibilityHidden(true)
            TextField("", text: $text, prompt: Text(prompt).foregroundStyle(Color.wbSecondary))
                .wbType(.introBody)
                .foregroundStyle(Color.wbInk)
                .focused($isFocused)
                .submitLabel(.search)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityLabel(label)
            if !text.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { text = "" }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.wbSecondary)
                    .frame(width: Spacing.touchTarget, height: Spacing.touchTarget)
                    .contentShape(.rect)
                    .padding(.trailing, -Spacing.sm)
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
            }
        }
        .padding(.horizontal, Spacing.lg)
        .frame(maxWidth: .infinity, minHeight: Self.height)
        .background(Color.wbFill, in: .capsule)
        .overlay {
            Capsule()
                .strokeBorder(Color.wbInk, lineWidth: Self.focusStroke)
                .opacity(isFocused ? 1 : 0)
        }
        .contentShape(.capsule)
        .onTapGesture { isFocused = true }
        .wbAnimation(Motion.standard, value: isFocused)
        .wbAnimation(Motion.arrival, value: text.isEmpty)
    }
}

#Preview("WBSearchField") {
    @Previewable @State var text = "night"
    @Previewable @State var empty = ""
    VStack {
        WBSearchField(text: $text, prompt: "Shows, artists, venues, people", label: "Search")
        WBSearchField(text: $empty, prompt: "Name or @username", label: "Search people")
    }
    .padding(Spacing.lg)
}
