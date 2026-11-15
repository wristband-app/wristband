//
//  LineupPlaceholderView.swift
//  wristband
//
//  Placeholder destination for the Lineup tab.
//  Real content will be added in F6-01.
//

import SwiftUI

// MARK: - LineupPlaceholderView

/// Placeholder screen for the Lineup tab.
///
/// Reserves bottom space via `.safeAreaInset` so content is never hidden
/// behind the floating tab bar.
struct LineupPlaceholderView: View {

    var body: some View {
        ScrollView {
            Text("Lineup")
                .wbType(.largeTitle)
                .foregroundStyle(Color.wbInk)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, Spacing.xxl)
        }
        .background(Color.wbPaper)
        .navigationTitle("Lineup")
        .safeAreaInset(edge: .bottom) {
            Color.clear
                .frame(height: FloatingTabBar.height + FloatingTabBar.bottomInset)
        }
    }
}

// MARK: - Preview

#Preview {
    NavigationStack {
        LineupPlaceholderView()
    }
}
