//
//  LogPhotosField.swift
//  wristband
//
//  DF-2c: the Log sheet's photo field. Design reference: V4Log lines 54-57 (64pt dashed add tile
//  + caption), extended with a thumbnail row and per-photo remove buttons.
//

import PhotosUI
import SwiftUI

struct LogPhotosField: View {

    @Bindable var vm: LogSheetViewModel
    var loader: any WristbandPhotoLoading = WristbandPhotoLoader.shared

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private static let tileSide: CGFloat = 64 // V4Log line 55

    private var hasPhotos: Bool { vm.photoCount > 0 }
    private var showsAddTile: Bool { vm.photosEditable && vm.remainingPhotoSlots > 0 && !vm.isProcessingPhotos }

    private var caption: String {
        vm.photosEditable
            ? "Add up to 4 photos.\nThey show on your post and the event."
            : "Photos couldn't load. You can add them later."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            if hasPhotos || vm.isProcessingPhotos {
                tileRow
                captionText
            } else {
                emptyLayout { addTile; captionText }
            }
            if let error = vm.photoError {
                Text(error)
                    .wbType(.caption)
                    .foregroundStyle(Color.wbDanger)
            }
        }
        .onChange(of: vm.pickerItems) { _, items in
            guard !items.isEmpty else { return }
            Task { await vm.pick(items) }
        }
        .onChange(of: vm.photoError) { _, error in
            if let error { AccessibilityNotification.Announcement(error).post() }
        }
        .wbAnimation(Motion.standard, value: vm.photoCount)
    }

    // MARK: - Pieces

    private var emptyLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Spacing.xs))
    }

    private var captionText: some View {
        Text(caption)
            .wbType(.caption)
            .foregroundStyle(Color.wbSecondary)
    }

    private var tileRow: some View {
        HStack(spacing: Spacing.xs) {
            ForEach(Array(vm.keptPhotos.enumerated()), id: \.element.id) { index, photo in
                removableTile(index: index) {
                    WristbandPhotoTile(path: photo.path, loader: loader)
                } remove: {
                    vm.remove(existing: photo)
                }
            }
            ForEach(Array(vm.newPhotos.enumerated()), id: \.element.id) { offset, photo in
                removableTile(index: vm.keptPhotos.count + offset) {
                    Image(uiImage: photo.thumbnail)
                        .resizable()
                        .scaledToFill()
                        .frame(width: Self.tileSide, height: Self.tileSide)
                        .clipShape(RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
                } remove: {
                    vm.remove(newPhotoID: photo.id)
                }
            }
            if vm.isProcessingPhotos {
                processingTile
            } else if showsAddTile {
                addTile
            }
        }
    }

    private func removableTile<Content: View>(
        index: Int,
        @ViewBuilder content: () -> Content,
        remove: @escaping () -> Void
    ) -> some View {
        let label = "Photo \(index + 1) of \(vm.photoCount)"
        return ZStack(alignment: .topTrailing) {
            content()
                .frame(width: Self.tileSide, height: Self.tileSide)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label)
                .accessibilityAction(named: "Remove", remove)
            if vm.photosEditable {
                Button(action: remove) {
                    Image(systemName: "xmark.circle.fill")
                        .font(WBType.headline.font)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(Color.wbInk, Color.wbPaper)
                        .frame(minWidth: Spacing.touchTarget, minHeight: Spacing.touchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .offset(x: Spacing.xs, y: -Spacing.xs) // hit area overlaps the tile corner
                .accessibilityLabel("Remove photo \(index + 1)")
            }
        }
        .frame(width: Self.tileSide, height: Self.tileSide)
    }

    private var processingTile: some View {
        Color.wbFill
            .frame(width: Self.tileSide, height: Self.tileSide)
            .clipShape(RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
            .overlay { ProgressView() }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Loading photos")
    }

    @ViewBuilder
    private var addTile: some View {
        if vm.photosEditable {
            PhotosPicker(
                selection: $vm.pickerItems,
                maxSelectionCount: max(1, vm.remainingPhotoSlots),
                selectionBehavior: .ordered,
                matching: .images,
                preferredItemEncoding: .compatible
            ) {
                addTileLabel
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add photos")
            .accessibilityValue(hasPhotos ? "\(vm.photoCount) of \(LogSheetViewModel.maxPhotos)" : "")
            .accessibilityHint("Opens the photo picker")
        } else {
            addTileLabel.accessibilityHidden(true)
        }
    }

    private var addTileLabel: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
                .fill(Color.wbPaper)
            RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
                .strokeBorder(Color.wbDashedStroke, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
            Image(systemName: "photo")
                .font(WBType.headline.font)
                .imageScale(.large)
                .foregroundStyle(Color.wbSecondary)
        }
        .frame(width: Self.tileSide, height: Self.tileSide)
    }
}

// MARK: - Previews

#if DEBUG
private let previewPhotos = (0..<4).map {
    WristbandPhoto(
        id: UUID(), wristbandID: UUID(),
        path: "11111111-1111-1111-1111-111111111111/22222222-2222-2222-2222-222222222222_\($0).jpg", position: $0
    )
}

private func previewJPEG() -> Data { PreviewImage.sample.jpegData(compressionQuality: 0.8) ?? Data() }

private struct PhotosFieldPreview: View {
    @State private var vm: LogSheetViewModel
    private let newCount: Int

    init(photos: [WristbandPhoto]?, newCount: Int = 0, processor: @escaping @Sendable (Data) throws -> Data = { $0 }) {
        _vm = State(wrappedValue: LogSheetViewModel(
            prefill: LogDraftPrefill(score: 8, note: "", visibility: .friends, serial: nil, photos: photos),
            processor: processor
        ))
        self.newCount = newCount
    }

    var body: some View {
        LogPhotosField(vm: vm, loader: PreviewPhotoLoader())
            .padding(.horizontal, Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.wbPaper)
            .task { await vm.add(photoData: Array(repeating: previewJPEG(), count: newCount)) }
    }
}

#Preview("Photos · empty") { PhotosFieldPreview(photos: []) }
#Preview("Photos · 2 existing") { PhotosFieldPreview(photos: Array(previewPhotos.prefix(2))) }
#Preview("Photos · 1 existing + 2 new") { PhotosFieldPreview(photos: Array(previewPhotos.prefix(1)), newCount: 2) }
#Preview("Photos · full (4)") { PhotosFieldPreview(photos: previewPhotos) }
#Preview("Photos · unavailable") { PhotosFieldPreview(photos: nil) }
#Preview("Photos · error") { PhotosFieldPreview(photos: [], newCount: 1, processor: { _ in throw WristbandPhotoError.invalidPath }) }
#Preview("Photos · AX5") { PhotosFieldPreview(photos: Array(previewPhotos.prefix(2))).environment(\.dynamicTypeSize, .accessibility5) }
#endif
