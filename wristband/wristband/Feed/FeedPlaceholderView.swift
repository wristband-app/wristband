//
//  FeedPlaceholderView.swift
//  wristband
//
//  Placeholder destination for the Feed tab.
//  Real content will be added in F7-02.
//

import SwiftUI

// MARK: - FeedPlaceholderView

/// Placeholder screen for the Feed tab.
///
/// Reserves bottom space via `.safeAreaInset` so content is never hidden
/// behind the floating tab bar.
struct FeedPlaceholderView: View {

    var body: some View {
        ScrollView {
            Text("Feed")
                .wbType(.largeTitle)
                .foregroundStyle(Color.wbInk)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, Spacing.xxl)
        }
        .background(Color.wbPaper)
        .navigationTitle("Feed")
        .safeAreaInset(edge: .bottom) {
            // Reserve space for the floating tab bar (height + bottom inset).
            Color.clear
                .frame(height: FloatingTabBar.height + FloatingTabBar.bottomInset)
        }
    }
}

// MARK: - Preview

#Preview {
    NavigationStack {
        FeedPlaceholderView()
    }
}
