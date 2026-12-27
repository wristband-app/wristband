//
//  StickyActionBar.swift
//  wristband
//
//  Surface-only container that pins a primary button at the bottom of the screen.
//  Callers attach this via `.safeAreaInset(edge: .bottom)` so content scrolls under it.
//
//  Usage:
//    ScrollView { ... }
//        .safeAreaInset(edge: .bottom) {
//            StickyActionBar {
//                Button("I was there") { ... }
//                    .buttonStyle(.wbOrange)
//            }
//        }
//
//  Background: .ultraThinMaterial (thin material per V4System.dc.html lines 136–137).
//  Reduce Transparency: swaps to solid wbPaper + a 1pt wbHairline top divider.
//  Side padding: Spacing.lg (20pt). Top/bottom padding: Spacing.sm (12pt).
//

import SwiftUI

// MARK: - Reduce Transparency override

extension EnvironmentValues {
    /// Writable override for Reduce Transparency used by `StickyActionBar`.
    ///
    /// `\.accessibilityReduceTransparency` is read-only in iOS 26 and cannot be set
    /// via `.environment(_:_:)` in previews. Set this to `true` in SwiftUI previews
    /// to simulate Reduce Transparency without a system-level setting.
    ///
    /// Example:
    /// ```swift
    /// #Preview("Reduce Transparency") {
    ///     StickyActionBar { ... }
    ///         .environment(\.wbReduceTransparency, true)
    /// }
    /// ```
    @Entry var wbReduceTransparency: Bool = false
}

// MARK: - StickyActionBar

/// Surface container for a bottom-anchored primary button.
///
/// Provides `.ultraThinMaterial` (or solid Paper under Reduce Transparency), standard
/// side margins and padding. The wrapped button provides its own height and style.
/// Callers position the bar via `.safeAreaInset(edge: .bottom)`.
struct StickyActionBar<Content: View>: View {

    @Environment(\.accessibilityReduceTransparency) private var systemReduceTransparency
    @Environment(\.wbReduceTransparency) private var wbReduceTransparencyOverride

    private var reduceTransparency: Bool { systemReduceTransparency || wbReduceTransparencyOverride }

    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            // Top hairline when material is replaced with solid paper (Reduce Transparency).
            if reduceTransparency {
                Color.wbHairline
                    .frame(height: 1)
            }
            content
                .padding(.horizontal, Spacing.lg)
                .padding(.vertical, Spacing.sm)
        }
        .frame(maxWidth: .infinity)
        .background {
            if reduceTransparency {
                Color.wbPaper.ignoresSafeArea(edges: .bottom)
            } else {
                // V4Event/V4Ticket: 0.76 white over the blur. Bare material reads grey and hides Fill buttons.
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .overlay(Color.wbPaper.opacity(0.76))
                    .ignoresSafeArea(edges: .bottom)
            }
        }
    }
}

// MARK: - Previews

#Preview("StickyActionBar") {
    ScrollView {
        VStack(spacing: 0) {
            ForEach(0..<24) { index in
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text("Show \(index + 1)")
                        .wbType(.rowTitle)
                        .foregroundStyle(Color.wbInk)
                    Text("Rogers Place · 2026")
                        .wbType(.rowVenue)
                        .foregroundStyle(Color.wbSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Spacing.lg)
                .padding(.vertical, Spacing.sm)

                if index < 23 {
                    Color.wbHairline
                        .frame(height: 1)
                        .padding(.leading, Spacing.lg)
                }
            }
        }
    }
    .background(Color.wbPaper)
    .safeAreaInset(edge: .bottom) {
        StickyActionBar {
            Button("I was there") { }
                .buttonStyle(.wbOrange)
        }
    }
}

#Preview("StickyActionBar · AX5") {
    ScrollView {
        ForEach(0..<12) { index in
            Text("Show \(index + 1)")
                .wbType(.rowTitle)
                .foregroundStyle(Color.wbInk)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Spacing.lg)
                .padding(.vertical, Spacing.sm)
        }
    }
    .background(Color.wbPaper)
    .safeAreaInset(edge: .bottom) {
        StickyActionBar {
            Button("I was there") { }
                .buttonStyle(.wbOrange)
        }
    }
    .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("StickyActionBar · Reduce Transparency") {
    // \.accessibilityReduceTransparency is read-only in iOS 26; use the custom \.wbReduceTransparency key.
    ScrollView {
        ForEach(0..<12) { index in
            Text("Show \(index + 1)")
                .wbType(.rowTitle)
                .foregroundStyle(Color.wbInk)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Spacing.lg)
                .padding(.vertical, Spacing.sm)
        }
    }
    .background(Color.wbPaper)
    .safeAreaInset(edge: .bottom) {
        StickyActionBar {
            Button("I was there") { }
                .buttonStyle(.wbOrange)
        }
    }
    .environment(\.wbReduceTransparency, true)
}
