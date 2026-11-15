//
//  SearchPlaceholderSheet.swift
//  wristband
//
//  Placeholder sheet for the search experience.
//  Real search will be implemented in a later ticket.
//

import SwiftUI

// MARK: - SearchPlaceholderSheet

/// Placeholder sheet presented when the user taps the orange (+) button.
///
/// Navigation bar contains a "Cancel" button (`.wbTextInk` style) that dismisses the sheet.
struct SearchPlaceholderSheet: View {

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                Text("Search placeholder")
                    .wbType(.body)
                    .foregroundStyle(Color.wbSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.top, Spacing.xxl)
            }
            .background(Color.wbPaper)
            .navigationTitle("Search")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) {
                        dismiss()
                    }
                    .buttonStyle(.wbTextInk)
                }
            }
        }
    }
}

// MARK: - Previews

#Preview("SearchPlaceholderSheet") {
    SearchPlaceholderSheet()
}

#Preview("SearchPlaceholderSheet · AX5") {
    SearchPlaceholderSheet()
        .environment(\.dynamicTypeSize, .accessibility5)
}
