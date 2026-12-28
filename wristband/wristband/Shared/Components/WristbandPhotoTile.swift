//
//  WristbandPhotoTile.swift
//  wristband
//
//  DF-2b: a wristband photo, square unless told otherwise. `wbFill` while loading and on failure (failure adds the
//  `photo` symbol). Decodes a thumbnail at display size, so full-size bitmaps are never held.
//  Carries no label of its own; the parent combines it into one element ("Photo X of N").
//

import SwiftUI
import UIKit

struct WristbandPhotoTile: View {
    let path: String
    var loader: any WristbandPhotoLoading = WristbandPhotoLoader.shared
    /// Width over height.
    var aspectRatio: CGFloat = 1
    var cornerRadius: CGFloat = Radius.field

    private enum Phase { case loading, loaded(UIImage), failed }

    @State private var phase: Phase = .loading
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Color.wbFill
            .aspectRatio(aspectRatio, contentMode: .fit)
            .overlay {
                GeometryReader { proxy in
                    content
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .task(id: path) { await load(filling: proxy.size) }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .loading:
            Color.clear
        case .loaded(let image):
            Image(uiImage: image).resizable().scaledToFill()
        case .failed:
            Image(systemName: "photo").foregroundStyle(Color.wbSecondary)
        }
    }

    private func load(filling size: CGSize) async {
        phase = .loading
        do {
            let data = try await loader.data(for: path)
            guard let image = UIImage(data: data),
                  let thumbnail = await image.byPreparingThumbnail(
                    ofSize: Self.pixelSize(of: image.size, filling: size, scale: displayScale)) else {
                phase = .failed
                return
            }
            phase = .loaded(thumbnail)
        } catch is CancellationError {
            return
        } catch {
            phase = .failed
        }
    }

    /// The photo's own shape, just big enough to cover the tile. Never upscales.
    static func pixelSize(of photo: CGSize, filling tile: CGSize, scale: CGFloat) -> CGSize {
        let ratio = max(tile.width * scale / photo.width, tile.height * scale / photo.height)
        guard ratio.isFinite, ratio > 0, ratio < 1 else { return photo }
        return CGSize(width: (photo.width * ratio).rounded(.up), height: (photo.height * ratio).rounded(.up))
    }
}

#if DEBUG
private let previewPath = "11111111-1111-1111-1111-111111111111/22222222-2222-2222-2222-222222222222_1.jpg"

#Preview("Photo tile") {
    HStack(spacing: Spacing.xs) {
        WristbandPhotoTile(path: previewPath, loader: PreviewPhotoLoader(mode: .loaded))
        WristbandPhotoTile(path: previewPath, loader: PreviewPhotoLoader(mode: .loading))
        WristbandPhotoTile(path: previewPath, loader: PreviewPhotoLoader(mode: .failing))
    }
    .padding(.horizontal, Spacing.lg)
    .background(Color.wbPaper)
}
#endif
