//
//  WristbandStackView.swift
//  wristband
//
//  A collapsed group of wristbands: the newest band on top, two coloured plates behind it
//  (V4Profile lines 62-65). The top band still goes through WristbandView. When
//  `moreCount` drops to 0 the plates fold into the band, so expand and collapse are one
//  continuous view rather than a swap. Only the `.yours` stack exists in the design.
//

import SwiftUI

struct WristbandStackView: View {

    let wristband: Wristband
    /// Wristbands hidden behind the top one. 0 means the stack is open (no plates).
    let moreCount: Int

    private var isStacked: Bool { moreCount > 0 }

    var body: some View {
        WristbandView(
            wristband: wristband,
            size: .row,
            variant: .yours,
            subtitleSuffix: isStacked ? "+\(moreCount) more" : nil
        )
        // A background shape takes the band's own size, so the plates always match its height.
        .background(alignment: .top) {
            ZStack {
                plate(0.35, inset: 22, offset: 20)
                plate(0.6, inset: 11, offset: 10)
            }
            .accessibilityHidden(true)
        }
        .padding(.bottom, isStacked ? 20 : 0) // room for the plates (76pt stack = 56 + 20)
    }

    private func plate(_ opacity: Double, inset: CGFloat, offset: CGFloat) -> some View {
        Capsule()
            .fill(wristband.style.color.opacity(opacity))
            .padding(.horizontal, isStacked ? inset : 0)
            .offset(y: isStacked ? offset : 0)
            .opacity(isStacked ? 1 : 0)
    }
}

#if DEBUG
private struct WristbandStackPreview: View {
    @State var moreCount: Int
    let wristband = ProfileFixtures.wristbands()[0].wristband

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            WristbandStackView(wristband: wristband, moreCount: moreCount)
            Button(moreCount > 0 ? "Expand" : "Collapse") {
                withAnimation(Motion.standard) { moreCount = moreCount > 0 ? 0 : 6 }
            }
            .buttonStyle(.wbFill)
        }
        .padding(Spacing.lg)
        .background(Color.wbPaper)
    }
}

#Preview("WristbandStackView · 2 wristbands") { WristbandStackPreview(moreCount: 1) }
#Preview("WristbandStackView · 7 wristbands") { WristbandStackPreview(moreCount: 6) }
#Preview("WristbandStackView · expanded") { WristbandStackPreview(moreCount: 0) }
#Preview("WristbandStackView · AX5") {
    WristbandStackPreview(moreCount: 6).environment(\.dynamicTypeSize, .accessibility5)
}
#endif
