//
//  FloatingTabBar.swift
//  wristband
//
//  Floating pill tab bar for the app shell.
//  Geometry and shadow values from V4Home.dc.html lines 122–124.
//
//  Background: .ultraThinMaterial (Reduce Transparency fallback: solid wbPaper + 1pt wbHairline).
//  Reuses \.wbReduceTransparency declared on StickyActionBar.swift.
//

import SwiftUI

// MARK: - FloatingTabBar

/// Floating pill tab bar with three permanent tabs (Feed, Lineup, Profile).
///
/// Renders on `.ultraThinMaterial` with two shadows: a 1pt ring and a drop shadow.
/// Under Reduce Transparency, the material is replaced with solid `wbPaper` and a
/// 1pt `wbHairline` top divider (clipped inside the pill so it curves with the capsule).
///
/// Usage:
/// ```swift
/// FloatingTabBar(selection: $selectedTab)
/// ```
struct FloatingTabBar: View {

    // MARK: - Layout constants (V4Home.dc.html line 123)

    /// Overall pill height in points. V4Home line 123 `height: 64px`.
    static let height: CGFloat = 64
    /// Pill corner radius. V4Home line 123 `border-radius: 32px`.
    static let cornerRadius: CGFloat = 32
    /// Inner padding around tab items. V4Home line 123 `padding: 6px`.
    static let innerPadding: CGFloat = 6
    /// Gap between adjacent tab items. V4Home line 123 `gap: 2px`.
    static let itemGap: CGFloat = 2

    // MARK: - Tab item constants (V4Home.dc.html line 124)

    /// Tab item height. V4Home line 124 `height: 52px`.
    static let itemHeight: CGFloat = 52
    /// Tab item corner radius. V4Home line 124 `border-radius: 26px`.
    static let itemCornerRadius: CGFloat = 26
    /// SF Symbol glyph size. V4Home line 124 SVG `width="22" height="22"`.
    static let iconSize: CGFloat = 22
    /// Gap between icon and label inside a tab item. V4Home line 124 `gap: 2px`.
    static let iconLabelGap: CGFloat = 2
    /// Selected item background opacity. V4Home line 124 `rgba(20,20,24,0.07)`.
    static let selectedBackgroundOpacity: Double = 0.07

    // MARK: - Shadow constants (V4Home.dc.html line 123)
    // CSS `box-shadow: 0 0 0 1px rgba(20,20,24,0.06), 0 12px 28px rgba(20,20,24,0.12)`.
    // CSS blur 28px ≈ SwiftUI radius 14 (Gaussian σ approximation).

    /// Ring stroke opacity. V4Home line 123 `rgba(20,20,24,0.06)`.
    static let ringStrokeOpacity: Double = 0.06
    /// Drop shadow colour opacity. V4Home line 123 `rgba(20,20,24,0.12)`.
    static let shadowOpacity: Double = 0.12
    /// Drop shadow radius (SwiftUI, translated from CSS blur 28px ÷ 2). V4Home line 123.
    static let shadowRadius: CGFloat = 14
    /// Drop shadow Y offset. V4Home line 123 `0 12px 28px`.
    static let shadowOffsetY: CGFloat = 12

    // MARK: - Layout insets (V4Home.dc.html line 122)

    /// Horizontal inset from screen edges for the outer overlay HStack. V4Home line 122 `left: 16px`.
    static let sideInset: CGFloat = 16
    /// Bottom inset from safe-area bottom for the outer overlay HStack. V4Home line 122 `bottom: 26px`.
    static let bottomInset: CGFloat = 26
    /// Gap between the tab bar and the search (+) button. V4Home line 122 `gap: 10px`.
    static let searchButtonGap: CGFloat = 10

    // MARK: - State

    @Binding var selection: AppTab

    @Environment(\.accessibilityReduceTransparency) private var systemReduceTransparency
    @Environment(\.wbReduceTransparency) private var wbReduceTransparencyOverride

    private var reduceTransparency: Bool { systemReduceTransparency || wbReduceTransparencyOverride }

    // MARK: - Body

    var body: some View {
        HStack(spacing: Self.itemGap) {
            ForEach(AppTab.allCases) { tab in
                tabItemButton(tab)
            }
        }
        .padding(Self.innerPadding)
        .background {
            if reduceTransparency {
                // Reduce Transparency: solid Paper with 1pt hairline at top.
                // Hairline is inside the clipShape so it curves with the capsule.
                ZStack(alignment: .top) {
                    Color.wbPaper
                    Color.wbHairline.frame(height: 1)
                }
            } else {
                Rectangle().fill(.ultraThinMaterial)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous))
        .overlay {
            // Ring: 1pt stroke at 6% ink opacity (V4Home line 123 `0 0 0 1px rgba(20,20,24,0.06)`).
            RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                .stroke(Color.wbInk.opacity(Self.ringStrokeOpacity), lineWidth: 1)
        }
        .shadow(
            color: Color.wbInk.opacity(Self.shadowOpacity),
            radius: Self.shadowRadius,
            x: 0,
            y: Self.shadowOffsetY
        )
    }

    // MARK: - Tab item

    @ViewBuilder
    private func tabItemButton(_ tab: AppTab) -> some View {
        let isSelected = tab == selection

        Button {
            selection = tab
        } label: {
            VStack(spacing: Self.iconLabelGap) {
                Image(systemName: isSelected ? tab.symbolSelected : tab.symbolUnselected)
                    // SF Symbol font: size from named constant; weight differentiates
                    // selected vs unselected (heavy ↔ regular). For list.number (no fill
                    // variant), the weight swap is the only visual differentiator.
                    .font(.system(size: Self.iconSize, weight: isSelected ? .heavy : .regular))
                    .accessibilityHidden(true)
                Text(tab.title)
                    .wbType(isSelected ? .tabLabelSelected : .tabLabel)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isSelected ? Color.wbInk : Color.wbTabInactive)
            .frame(maxWidth: .infinity, minHeight: Self.itemHeight)
            .background(
                RoundedRectangle(cornerRadius: Self.itemCornerRadius, style: .continuous)
                    .fill(
                        isSelected
                            ? Color.wbInk.opacity(Self.selectedBackgroundOpacity)
                            : Color.clear
                    )
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

// MARK: - Previews

#Preview("FloatingTabBar") {
    @Previewable @State var selection: AppTab = .feed

    VStack {
        Spacer()
        FloatingTabBar(selection: $selection)
            .padding(.horizontal, FloatingTabBar.sideInset)
            .padding(.bottom, FloatingTabBar.bottomInset)
    }
    .background(Color.wbPaper)
}

#Preview("FloatingTabBar · AX5") {
    @Previewable @State var selection: AppTab = .feed

    VStack {
        Spacer()
        FloatingTabBar(selection: $selection)
            .padding(.horizontal, FloatingTabBar.sideInset)
            .padding(.bottom, FloatingTabBar.bottomInset)
    }
    .background(Color.wbPaper)
    .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("FloatingTabBar · Reduce Transparency") {
    @Previewable @State var selection: AppTab = .feed

    VStack {
        Spacer()
        FloatingTabBar(selection: $selection)
            .padding(.horizontal, FloatingTabBar.sideInset)
            .padding(.bottom, FloatingTabBar.bottomInset)
    }
    .background(Color.wbPaper)
    .environment(\.wbReduceTransparency, true)
}
