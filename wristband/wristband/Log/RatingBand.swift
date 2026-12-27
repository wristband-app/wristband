//
//  RatingBand.swift
//  wristband
//
//  The rating control: a wristband with eleven holes, fastened at the score you pick.
//  Design: design/v8/Log.dc.html.
//

import SwiftUI

struct RatingBand: View {

    let color: Color
    let score: Int?
    let onRate: (Int) -> Void
    let onAdjust: (AccessibilityAdjustmentDirection) -> Void

    @State private var width: CGFloat = 0
    @State private var isDragging = false

    private let height: CGFloat = 68
    private let inset: CGFloat = Spacing.md

    var body: some View {
        VStack(spacing: Spacing.xs) {
            ZStack(alignment: .leading) {
                color
                ForEach(0...10, id: \.self) { index in
                    Circle()
                        .fill(Color.white)
                        .overlay { Circle().strokeBorder(Color.wbInk, lineWidth: 2) }
                        .frame(width: 14, height: 14)
                        .position(x: x(of: index), y: height / 2)
                }
                if let score {
                    clasp(score).transition(.scale.combined(with: .opacity))
                }
            }
            .frame(height: height)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        isDragging = true
                        rate(at: value.location.x)
                    }
                    .onEnded { _ in isDragging = false }
            )
            .wbAnimation(Motion.flick, value: score)
            .wbAnimation(Motion.flick, value: isDragging)

            HStack {
                Text("Walked out")
                Spacer()
                Text("All-time best")
            }
            .wbType(.meta)
            .foregroundStyle(Color.wbSecondary)
            .padding(.horizontal, Spacing.lg)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Rating")
        .accessibilityValue(score.map { "\($0) out of 10, \(LogSheetViewModel.ratingWord(for: $0))" } ?? "Not rated")
        .accessibilityAdjustableAction(onAdjust)
    }

    private func clasp(_ score: Int) -> some View {
        Text("\(score)")
            .wbType(.groupTitle)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .foregroundStyle(.white)
            .contentTransition(.numericText(value: Double(score)))
            .frame(width: 46, height: 46)
            .background(Color.wbInk, in: .circle)
            .background { Circle().fill(.white).padding(-4) }
            .wbMotionScale(isDragging ? 1.14 : 1)
            .position(x: x(of: score), y: height / 2)
    }

    private var step: CGFloat { max(0, width - inset * 2) / 11 }

    private func x(of index: Int) -> CGFloat { inset + step * (CGFloat(index) + 0.5) }

    private func rate(at location: CGFloat) {
        guard step > 0 else { return }
        let new = min(10, max(0, Int(((location - inset) / step).rounded(.down))))
        if new != score { onRate(new) }
    }
}

#Preview("Rating band") {
    @Previewable @State var score: Int? = 9
    VStack(spacing: Spacing.xl) {
        RatingBand(color: .wbShowPink, score: score, onRate: { score = $0 }, onAdjust: { _ in })
        Button("No rating") { score = nil }
    }
}
