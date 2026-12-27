//
//  ArtistDiscButton.swift
//  wristband
//
//  F9-03b: one artist cell in the A11 grid. V4Artists: 96pt disc with a dark radial gradient,
//  monogram, 3pt paper gap plus 3pt orange ring and a 28pt check badge when picked.
//

import SwiftUI

struct ArtistDiscButton: View {

    let name: String
    let index: Int
    let isSelected: Bool
    var photoURL: URL? = nil
    var fallbackPhotoURL: URL? = nil
    let action: () -> Void

    static let discDiameter: CGFloat = 96           // V4Artists: 96px
    static let labelGap: CGFloat = 8                // V4Artists: gap 8px
    private static let ringWidth: CGFloat = 3       // V4Artists: 0 0 0 3px paper, 0 0 0 6px orange
    private static let badgeDiameter: CGFloat = 28  // V4Artists: 28px
    private static let glowCentreX: [CGFloat] = [0.72, 0.28, 0.55] // V4Artists: [72, 28, 55][i % 3]

    // V4Artists: radial-gradient(120% 90%); a circle takes one fraction, so use the midpoint.
    private static let glowRadiusFraction: CGFloat = 1.05

    var body: some View {
        Button(action: action) {
            VStack(spacing: Self.labelGap) {
                disc
                Text(name)
                    .wbType(.artistLabel)
                    .foregroundStyle(Color.wbInk)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHint(isSelected ? "Removes from your favourite artists" : "Adds to your favourite artists")
    }

    private var disc: some View {
        discArtwork
            .frame(width: Self.discDiameter, height: Self.discDiameter)
            .clipShape(Circle())
            .background {
                if isSelected {
                    Circle().fill(Color.wbOrange).padding(-2 * Self.ringWidth)
                    Circle().fill(Color.wbPaper).padding(-Self.ringWidth)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if isSelected {
                    Image(systemName: "checkmark")
                        .wbType(.caption)
                        .fontWeight(.heavy)
                        .foregroundStyle(Color.wbPaper)
                        .frame(width: Self.badgeDiameter, height: Self.badgeDiameter)
                        .background {
                            Circle().fill(Color.wbOrange)
                            Circle().strokeBorder(Color.wbPaper, lineWidth: Self.ringWidth).padding(-Self.ringWidth)
                        }
                        .accessibilityHidden(true)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .wbAnimation(Motion.standard, value: isSelected)
    }

    @ViewBuilder
    private var discArtwork: some View {
        if let photoURL {
            AsyncImage(url: photoURL) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                case .failure:
                    if let fallbackPhotoURL {
                        AsyncImage(url: fallbackPhotoURL) { fallbackPhase in
                            switch fallbackPhase {
                            case .success(let image):
                                image.resizable().scaledToFill()
                            case .empty:
                                Circle().fill(Color.wbFill)
                            case .failure:
                                monogramDisc
                            @unknown default:
                                monogramDisc
                            }
                        }
                    } else {
                        monogramDisc
                    }
                case .empty:
                    Circle().fill(Color.wbFill)
                @unknown default:
                    monogramDisc
                }
            }
        } else {
            monogramDisc
        }
    }

    private var monogramDisc: some View {
        ZStack {
            Circle().fill(
                EllipticalGradient(
                    stops: [
                        .init(color: .wbPosterGlow, location: 0),
                        .init(color: .wbPosterMid, location: 0.6),
                        .init(color: .wbInk, location: 1),
                    ],
                    center: UnitPoint(x: Self.glowCentreX[index % Self.glowCentreX.count], y: 0.18),
                    endRadiusFraction: Self.glowRadiusFraction
                )
            )
            Text(ArtistCatalog.monogram(for: name))
                .wbType(.artistMonogram)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(Color.wbPaper)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - ArtistDiscSkeleton

/// Static placeholder matching `ArtistDiscButton`'s circular photo and label geometry.
struct ArtistDiscSkeleton: View {

    private static let labelWidth: CGFloat = 72
    private static let labelHeight: CGFloat = 14
    private static let labelRadius: CGFloat = 6

    var body: some View {
        VStack(spacing: ArtistDiscButton.labelGap) {
            Circle()
                .fill(Color.wbFill)
                .frame(width: ArtistDiscButton.discDiameter, height: ArtistDiscButton.discDiameter)
            RoundedRectangle(cornerRadius: Self.labelRadius, style: .continuous)
                .fill(Color.wbFill)
                .frame(width: Self.labelWidth, height: Self.labelHeight)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .accessibilityHidden(true)
    }
}

#Preview("ArtistDiscButton") {
    HStack(alignment: .top, spacing: 10) {
        ArtistDiscButton(name: "Night Fever", index: 0, isSelected: true) {}
        ArtistDiscButton(name: "Glass Coast", index: 1, isSelected: false) {}
        ArtistDiscButton(name: "Moth & Wire", index: 2, isSelected: false) {}
    }
    .padding(Spacing.lg)
    .background(Color.wbPaper)
}

#Preview("ArtistDiscSkeleton") {
    HStack(alignment: .top, spacing: 10) {
        ArtistDiscSkeleton()
        ArtistDiscSkeleton()
        ArtistDiscSkeleton()
    }
    .padding(Spacing.lg)
    .background(Color.wbPaper)
}
