//
//  ArtistDiscButton.swift
//  wristband
//
//  One artist in the grid (design/v8/Artists.dc.html): their photo, or a patterned disc, which
//  shrinks inside an ink ring and gets a check when picked.
//

import SwiftUI

struct ArtistDiscButton: View {

    let name: String
    let isSelected: Bool
    var photoURL: URL? = nil
    var fallbackPhotoURL: URL? = nil
    let action: () -> Void

    static let discDiameter: CGFloat = 88
    static let labelGap: CGFloat = Spacing.xs
    private static let ringWidth: CGFloat = 3
    private static let badgeDiameter: CGFloat = 40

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
        .buttonStyle(.wbPress)
        .sensoryFeedback(Haptics.selection(), trigger: isSelected)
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
                    Circle().fill(Color.wbInk).padding(-2 * Self.ringWidth)
                    Circle().fill(Color.wbPaper).padding(-Self.ringWidth)
                }
            }
            .overlay {
                if isSelected {
                    Image(systemName: "checkmark")
                        .wbType(.headline)
                        .foregroundStyle(Color.wbPaper)
                        .frame(width: Self.badgeDiameter, height: Self.badgeDiameter)
                        .background(Color.wbInk, in: .circle)
                        .accessibilityHidden(true)
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                }
            }
            .scaleEffect(isSelected ? 0.9 : 1)
            .wbAnimation(Motion.arrival, value: isSelected)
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
                                patternDisc
                            @unknown default:
                                patternDisc
                            }
                        }
                    } else {
                        patternDisc
                    }
                case .empty:
                    Circle().fill(Color.wbFill)
                @unknown default:
                    patternDisc
                }
            }
        } else {
            patternDisc
        }
    }

    private var patternDisc: some View {
        let style = BandStyle(seed: name)
        return style.color.overlay(BandPattern(pattern: style.pattern, scale: 1.2))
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
        ArtistDiscButton(name: "Night Fever", isSelected: true) {}
        ArtistDiscButton(name: "Glass Coast", isSelected: false) {}
        ArtistDiscButton(name: "Moth & Wire", isSelected: false) {}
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
