//
//  ShareLayoutTile.swift
//  wristband
//
//  One layout choice in the Share grid (V4Share tile): checkerboard to show transparency,
//  the live export canvas scaled to fit, and a white ring plus check when selected.
//

import SwiftUI

// MARK: - ShareCheckerboard

/// 8pt squares marking transparency (V4Share: repeating-conic-gradient, 16pt period).
struct ShareCheckerboard: View {
    private let square: CGFloat = 8

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.wbNightTile))
            for row in 0..<Int((size.height / square).rounded(.up)) {
                for column in 0..<Int((size.width / square).rounded(.up)) where (row + column).isMultiple(of: 2) {
                    let rect = CGRect(x: CGFloat(column) * square, y: CGFloat(row) * square, width: square, height: square)
                    context.fill(Path(rect), with: .color(.wbNightChecker))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - ShareLayoutTile

struct ShareLayoutTile: View {

    let layout: ShareLayout
    let wristband: Wristband
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            ShareCheckerboard()
                .overlay {
                    GeometryReader { proxy in
                        let fit = min(
                            proxy.size.width / ShareRenderer.canvasSize.width,
                            proxy.size.height / ShareRenderer.canvasSize.height
                        )
                        ShareCanvasView(layout: layout, wristband: wristband)
                            .scaleEffect(fit)
                            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: Radius.shareTile, style: .continuous))
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: Radius.shareTile, style: .continuous)
                            .strokeBorder(Color.white, lineWidth: 2.5)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if isSelected { checkBadge }
                }
                .contentShape(RoundedRectangle(cornerRadius: Radius.shareTile, style: .continuous))
        }
        .buttonStyle(.wbPress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(layout.accessibilityLabel)
        .accessibilityHint("Uses this layout for your share image.")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var checkBadge: some View {
        Circle()
            .fill(Color.white)
            .frame(width: 22, height: 22)
            .overlay {
                Image(systemName: "checkmark")
                    .resizable()
                    .scaledToFit()
                    .fontWeight(.bold)
                    .foregroundStyle(Color.wbInk)
                    .frame(width: 13, height: 13)
            }
            .padding(Spacing.xs)
            .accessibilityHidden(true)
    }
}

// MARK: - Previews

private let previewDate = Calendar(identifier: .gregorian)
    .date(from: DateComponents(year: 2026, month: 11, day: 7))!
private let previewBand = Wristband(eventName: "Night Fever", venueName: "Rogers Place", date: previewDate, score: 9, serial: 24)

#Preview("Tiles · selected and not") {
    HStack(spacing: Spacing.sm) {
        ForEach(Array(ShareLayout.allCases.enumerated()), id: \.element) { index, layout in
            ShareLayoutTile(layout: layout, wristband: previewBand, isSelected: index == 0) {}
                .frame(width: 110, height: 190)
        }
    }
    .padding(Spacing.lg)
    .background(Color.wbNight)
}
