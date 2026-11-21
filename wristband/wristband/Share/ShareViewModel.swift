//
//  ShareViewModel.swift
//  wristband
//
//  State for the Share screen: selected layout, its rendered image, copy/save actions and toasts.
//  Only the selected layout's image is held (three 1080×1920 bitmaps would be about 25 MB).
//

import SwiftUI
import UniformTypeIdentifiers

@Observable
final class ShareViewModel {

    typealias Renderer = @MainActor (ShareLayout, Wristband) -> SharedStoryImage?

    let wristband: Wristband
    private(set) var selected: ShareLayout = .wristband
    private(set) var image: SharedStoryImage?
    var toast: WBToastContent?
    private var isSaving = false

    private let renderer: Renderer
    private let copyToPasteboard: (Data) -> Void
    private let photoSaver: any PhotoSaving

    init(
        wristband: Wristband,
        renderer: @escaping Renderer = { ShareRenderer.render(layout: $0, wristband: $1) },
        copyToPasteboard: @escaping (Data) -> Void = {
            UIPasteboard.general.setData($0, forPasteboardType: UTType.png.identifier)
        },
        photoSaver: any PhotoSaving = PhotoLibrarySaver()
    ) {
        self.wristband = wristband
        self.renderer = renderer
        self.copyToPasteboard = copyToPasteboard
        self.photoSaver = photoSaver
        image = renderer(.wristband, wristband)
    }

    func select(_ layout: ShareLayout) {
        guard layout != selected else { return }
        selected = layout
        image = renderer(layout, wristband)
    }

    func copySticker() {
        guard let image else { return }
        copyToPasteboard(image.data)
        toast = WBToastContent(message: "Copied. Paste it into your story.", variant: .success)
    }

    func save() async {
        guard let image, !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await photoSaver.savePNG(image.data)
            toast = WBToastContent(message: "Saved to Photos.", variant: .success)
        } catch PhotoSaveError.denied {
            toast = WBToastContent(message: "Couldn't save. Allow Photos access in Settings.", variant: .error)
        } catch {
            toast = WBToastContent(message: "Couldn't save. Try again.", variant: .error)
        }
    }
}
