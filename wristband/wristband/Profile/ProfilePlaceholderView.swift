//
//  ProfilePlaceholderView.swift
//  wristband
//
//  Placeholder destination for the Profile tab.
//  Real content will be added in F5-01.
//
//  F1-05: adds a trailing settings glyph (slider.horizontal.3) in the navigation
//         bar that presents the interim SettingsSheet.
//

import SwiftUI

// MARK: - ProfilePlaceholderView

/// Placeholder screen for the Profile tab.
///
/// Reserves bottom space via `.safeAreaInset` so content is never hidden
/// behind the floating tab bar. The trailing settings glyph opens the
/// interim SettingsSheet (F1-05; F10 will add the full settings flow).
struct ProfilePlaceholderView: View {

    @State private var showSettings = false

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
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showSettings = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .foregroundStyle(Color.wbInk)
                }
                .accessibilityLabel("Settings")
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheet()
        }
        // Fire haptic only on false → true (sheet opening). Dismiss produces no haptic.
        .sensoryFeedback(Haptics.sheetOpen(), trigger: showSettings) { _, new in new }
    }
}

// MARK: - Preview

#Preview("ProfilePlaceholderView — with settings glyph") {
    NavigationStack {
        ProfilePlaceholderView()
    }
    .environment(AuthStore(client: nil))
    .environment(AppRouter())
}
