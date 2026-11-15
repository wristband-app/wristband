//
//  SearchButton.swift
//  wristband
//
//  Orange circular (+) button that opens the search sheet.
//  Geometry and shadow values from V4Home.dc.html line 126.
//
//  Shadow: CSS `box-shadow: 0 12px 28px rgba(228,65,10,0.32)`.
//  CSS blur 28px ≈ SwiftUI radius 14 (Gaussian σ approximation).
//

import SwiftUI

// MARK: - SearchButton

/// Orange 64pt circle button with a white `plus` SF Symbol.
///
/// Fires `action` on tap with press feedback via `wbPressTransform`.
/// Accessibility label is "Search events" per the F0-06 ticket (exposed as
/// `SearchButton.accessibilityLabel` for unit-test assertions).
///
/// Source: V4Home.dc.html line 126.
struct SearchButton: View {

    // MARK: - Constants (V4Home.dc.html line 126)

    /// Circle diameter. V4Home line 126 `width: 64px; height: 64px`.
    static let diameter: CGFloat = 64
    /// SF Symbol glyph size. V4Home line 126 SVG `width="28" height="28"`.
    // Single intentional exception to "no raw sizes in views": size declared as
    // a named constant here and consumed only via this constant.
    static let iconSize: CGFloat = 28
    /// Shadow colour opacity. V4Home line 126 `rgba(228,65,10,0.32)`.
    static let shadowOpacity: Double = 0.32
    /// Shadow radius (SwiftUI, translated from CSS blur 28px ÷ 2). V4Home line 126.
    static let shadowRadius: CGFloat = 14
    /// Shadow Y offset. V4Home line 126 `0 12px 28px`.
    static let shadowOffsetY: CGFloat = 12
    /// VoiceOver label for the button. F0-06 ticket requirement.
    static let accessibilityLabel: String = "Search events"

    // MARK: - Properties

    let action: () -> Void

    // MARK: - Body

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.system(size: Self.iconSize, weight: .heavy))
                .foregroundStyle(Color.wbPaper)
                .frame(width: Self.diameter, height: Self.diameter)
                .background(Circle().fill(Color.wbOrange))
        }
        .buttonStyle(SearchButtonStyle())
        .shadow(
            color: Color.wbOrange.opacity(Self.shadowOpacity),
            radius: Self.shadowRadius,
            x: 0,
            y: Self.shadowOffsetY
        )
        .accessibilityLabel(Self.accessibilityLabel)
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - SearchButtonStyle

/// Local ButtonStyle that applies `wbPressTransform` press feedback.
/// Reuses the free function from `WBButtonStyles.swift`; does not duplicate the logic.
private struct SearchButtonStyle: ButtonStyle {

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var wbReduceMotionOverride

    private var reduceMotion: Bool { systemReduceMotion || wbReduceMotionOverride }

    func makeBody(configuration: Configuration) -> some View {
        let transform = wbPressTransform(isPressed: configuration.isPressed, reduceMotion: reduceMotion)
        configuration.label
            .scaleEffect(transform.scale)
            .opacity(transform.opacity)
            .animation(.easeOut(duration: Motion.pressDuration), value: configuration.isPressed)
    }
}

// MARK: - Previews

#Preview("SearchButton") {
    VStack {
        Spacer()
        HStack {
            Spacer()
            SearchButton { }
                .padding(.trailing, FloatingTabBar.sideInset)
                .padding(.bottom, FloatingTabBar.bottomInset)
        }
    }
    .background(Color.wbPaper)
}

#Preview("SearchButton · AX5") {
    VStack {
        Spacer()
        HStack {
            Spacer()
            SearchButton { }
                .padding(.trailing, FloatingTabBar.sideInset)
                .padding(.bottom, FloatingTabBar.bottomInset)
        }
    }
    .background(Color.wbPaper)
    .environment(\.dynamicTypeSize, .accessibility5)
}
