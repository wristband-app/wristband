//
//  SettingsSheet.swift
//  wristband
//
//  Interim Settings sheet (A10 — F1-05). One row: "Sign out".
//  F10 will expand this into the full Settings screen (or replace it with
//  a NavigationStack push).
//
//  Reads AuthStore and AppRouter from the SwiftUI environment so the caller
//  only needs to present the sheet; no callback plumbing required.
//

import SwiftUI

// MARK: - SettingsSheet

/// Interim Settings sheet with a single Sign out row.
///
/// This is a temporary surface; F10 will expand it into the real Settings.
/// Sheet is solid `.wbPaper` over the system-dimmed background — no material.
struct SettingsSheet: View {

    @Environment(AuthStore.self) private var auth
    @Environment(AppRouter.self) private var router

    // Scale the detent with Dynamic Type so the row is never clipped at AX5.
    // At AX5 (body scale ≈ 1.76×), 180pt grows to ≈ 317pt — safely above the
    // scaled content height.
    @ScaledMetric(relativeTo: .body) private var sheetHeight: CGFloat = 180

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {

            Text("Settings")
                .wbType(.title)
                .foregroundStyle(Color.wbInk)
                .padding(.horizontal, Spacing.lg)
                .padding(.top, Spacing.lg)
                .padding(.bottom, Spacing.md)

            // 1pt hairline divider between title and the first row.
            Color.wbHairline
                .frame(height: 1)

            // Sign out row — 44pt minimum hit area, left-aligned.
            Button {
                Task { await auth.signOut(router: router) }
            } label: {
                SignOutRowLabel()
            }
            .disabled(auth.isLoading)

            Spacer(minLength: 0)
        }
        .background(Color.wbPaper)
        .presentationDetents([.height(sheetHeight)])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - SignOutRowLabel

/// Label for the Sign out button. Reads `.isEnabled` to apply the design-system
/// disabled rule (fill background + secondary text; never opacity).
private struct SignOutRowLabel: View {

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Text("Sign out")
            .wbType(.body)
            .foregroundStyle(isEnabled ? Color.wbDanger : Color.wbSecondary)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal, Spacing.lg)
            .background(isEnabled ? Color.clear : Color.wbFill)
    }
}

// MARK: - Previews

#Preview("SettingsSheet — Default") {
    Color.wbPaper
        .ignoresSafeArea()
        .sheet(isPresented: .constant(true)) {
            SettingsSheet()
                .environment(AuthStore(client: nil))
                .environment(AppRouter())
        }
}

#Preview("SettingsSheet — AX5") {
    Color.wbPaper
        .ignoresSafeArea()
        .sheet(isPresented: .constant(true)) {
            SettingsSheet()
                .environment(AuthStore(client: nil))
                .environment(AppRouter())
                .environment(\.dynamicTypeSize, .accessibility5)
        }
}

#Preview("SettingsSheet — Reduce Motion") {
    Color.wbPaper
        .ignoresSafeArea()
        .sheet(isPresented: .constant(true)) {
            SettingsSheet()
                .environment(AuthStore(client: nil))
                .environment(AppRouter())
                .environment(\.wbReduceMotion, true)
        }
}
