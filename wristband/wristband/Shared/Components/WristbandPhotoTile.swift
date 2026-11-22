//
//  WristbandPhotoTile.swift
//  wristband
//
//  DF-2b: a square wristband photo. `wbFill` while loading and on failure (failure adds the
//  `photo` symbol). Decodes a thumbnail at display size, so full-size bitmaps are never held.
//  Carries no label of its own; the parent combines it into one element ("Photo X of N").
//

import SwiftUI
import UIKit

struct WristbandPhotoTile: View {
    let path: String
    var loader: any WristbandPhotoLoading = WristbandPhotoLoader.shared

    private enum Phase { case loading, loaded(UIImage), failed }

    @State private var phase: Phase = .loading
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Color.wbFill
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                GeometryReader { proxy in
                    content(side: proxy.size.width)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .task(id: path) { await load(side: proxy.size.width) }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
    }

    @ViewBuilder
    private func content(side: CGFloat) -> some View {
        switch phase {
        case .loading:
            Color.clear
        case .loaded(let image):
            Image(uiImage: image).resizable().scaledToFill()
        case .failed:
            Image(systemName: "photo").foregroundStyle(Color.wbSecondary)
        }
    }

    private func load(side: CGFloat) async {
        phase = .loading
        do {
            let data = try await loader.data(for: path)
            let pixelSide = max(side, 1) * displayScale
            guard let image = UIImage(data: data),
                  let thumbnail = await image.byPreparingThumbnail(ofSize: CGSize(width: pixelSide, height: pixelSide)) else {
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
