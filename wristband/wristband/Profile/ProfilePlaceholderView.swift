//
//  ProfilePlaceholderView.swift
//  wristband
//
//  Placeholder destination for the Profile tab.
//  Real content will be added in F5-01.
//

import SwiftUI

// MARK: - ProfilePlaceholderView

/// Placeholder screen for the Profile tab.
///
/// Reserves bottom space via `.safeAreaInset` so content is never hidden
/// behind the floating tab bar.
struct ProfilePlaceholderView: View {

    var body: some View {
        ScrollView {
            Text("Profile")
                .wbType(.largeTitle)
                .foregroundStyle(Color.wbInk)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, Spacing.xxl)
        }
        .background(Color.wbPaper)
        .navigationTitle("Profile")
        .safeAreaInset(edge: .bottom) {
            Color.clear
                .frame(height: FloatingTabBar.height + FloatingTabBar.bottomInset)
        }
    }
}

// MARK: - Preview

#Preview {
    NavigationStack {
        ProfilePlaceholderView()
    }
}
