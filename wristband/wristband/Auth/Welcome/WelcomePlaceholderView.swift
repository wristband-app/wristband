//
//  WelcomePlaceholderView.swift
//  wristband
//
//  Placeholder for A04 Welcome. F1-02 replaces this entire file with the real
//  Welcome screen (sign-in + create-account flows).
//
//  This view intentionally has no calls to action — it exists only so the
//  splash can advance to a valid destination while F1-02 is in progress.
//

import SwiftUI

// MARK: - WelcomePlaceholderView

/// Placeholder destination shown when the user has no active session.
///
/// F1-02 replaces this file with the real A04 Welcome screen.
struct WelcomePlaceholderView: View {

    var body: some View {
        Text("Welcome")
            .wbType(.largeTitle)
            .foregroundStyle(Color.wbInk)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.wbPaper)
    }
}

// MARK: - Previews

#Preview("WelcomePlaceholderView") {
    WelcomePlaceholderView()
}
