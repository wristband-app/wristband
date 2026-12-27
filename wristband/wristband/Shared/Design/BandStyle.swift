//
//  BandStyle.swift
//  wristband
//
//  The colour and pattern a show wears on every screen (design/v8/System.dc.html).
//  Picked from the event ID, so everyone who was at a show sees the same band.
//

import SwiftUI

struct BandStyle: Hashable, Sendable {

    enum Hue: Int, CaseIterable, Sendable {
        case pink, blue, violet, mint, yellow, coral
    }

    enum Pattern: Int, CaseIterable, Sendable {
        case stripes, dots, check, bars, scales, lines
    }

    let hue: Hue
    let pattern: Pattern

    init(hue: Hue, pattern: Pattern) {
        self.hue = hue
        self.pattern = pattern
    }

    init(eventID: UUID) {
        self.init(seed: eventID.uuidString)
    }

    /// FNV-1a rather than `Hasher`, which gives a different answer on every launch.
    init(seed: String) {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in seed.utf8 {
            hash = (hash ^ UInt64(byte)) &* 0x0000_0100_0000_01b3
        }
        // FNV alone clumps on similar seeds, so mix the bits once (MurmurHash3's finaliser).
        hash ^= hash >> 33
        hash = hash &* 0xff51_afd7_ed55_8ccd
        hash ^= hash >> 33
        let slot = Int(hash % 36)
        self.init(hue: Hue.allCases[slot % 6], pattern: Pattern.allCases[slot / 6])
    }

    /// Text on this colour is always `wbInk`.
    var color: Color {
        switch hue {
        case .pink:   .wbShowPink
        case .blue:   .wbShowBlue
        case .violet: .wbShowViolet
        case .mint:   .wbShowMint
        case .yellow: .wbShowYellow
        case .coral:  .wbShowCoral
        }
    }
}

extension Wristband {
    var style: BandStyle {
        eventID.map(BandStyle.init(eventID:)) ?? BandStyle(seed: eventName + venueName)
    }
}

// MARK: - Pattern fill

/// The show's pattern, tiled from the top-left corner. Decorative.
struct BandPattern: View {

    let pattern: BandStyle.Pattern
    /// 1 on a band; about 2.4 on a full-width header.
    var scale: CGFloat = 1
    var color: Color = .wbInk

    var body: some View {
        Canvas { context, size in
            context.fill(Self.path(pattern, in: size, scale: scale), with: .color(color))
        }
        .accessibilityHidden(true)
    }

    static func path(_ pattern: BandStyle.Pattern, in size: CGSize, scale k: CGFloat) -> Path {
        var path = Path()
        switch pattern {
        case .stripes:
            // 5pt of ink every 14pt, measured across a stripe that leans 25° from vertical.
            let lean = size.height * tan(25 * .pi / 180)
            let step = 14 * k / cos(25 * .pi / 180)
            let width = 5 * k / cos(25 * .pi / 180)
            for x in stride(from: -step, to: size.width + lean, by: step) {
                path.addLines([
                    CGPoint(x: x, y: 0), CGPoint(x: x + width, y: 0),
                    CGPoint(x: x + width - lean, y: size.height), CGPoint(x: x - lean, y: size.height),
                ])
                path.closeSubpath()
            }
        case .dots:
            let step = 13 * k, radius = 3.4 * k
            for y in stride(from: step / 2, to: size.height + radius, by: step) {
                for x in stride(from: step / 2, to: size.width + radius, by: step) {
                    path.addEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
                }
            }
        case .check:
            let cell = 9 * k
            for (row, y) in stride(from: 0, to: size.height, by: cell).enumerated() {
                for x in stride(from: row.isMultiple(of: 2) ? cell : 0, to: size.width, by: cell * 2) {
                    path.addRect(CGRect(x: x, y: y, width: cell, height: cell))
                }
            }
        case .bars:
            for x in stride(from: 0, to: size.width, by: 10 * k) {
                path.addRect(CGRect(x: x, y: 0, width: 4 * k, height: size.height))
            }
        case .scales:
            let stepX = 19 * k, stepY = 11 * k
            for y in stride(from: stepY, to: size.height + stepY, by: stepY) {
                for x in stride(from: stepX / 2, to: size.width + stepX / 2, by: stepX) {
                    var arch = Path()
                    arch.addArc(center: CGPoint(x: x, y: y), radius: 7 * k,
                                startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                    path.addPath(arch.strokedPath(StrokeStyle(lineWidth: 3.2 * k)))
                }
            }
        case .lines:
            for y in stride(from: size.height - 3 * k, to: -3 * k, by: -9 * k) {
                path.addRect(CGRect(x: 0, y: y, width: size.width, height: 3 * k))
            }
        }
        return path
    }
}

#Preview("Band styles") {
    ScrollView {
        LazyVGrid(columns: Array(repeating: GridItem(spacing: Spacing.xs), count: 6), spacing: Spacing.xs) {
            ForEach(BandStyle.Pattern.allCases, id: \.self) { pattern in
                ForEach(BandStyle.Hue.allCases, id: \.self) { hue in
                    BandPattern(pattern: pattern)
                        .background(BandStyle(hue: hue, pattern: pattern).color)
                        .frame(height: 60)
                        .clipShape(.rect(cornerRadius: Radius.row))
                }
            }
        }
        .padding(Spacing.lg)
    }
}
