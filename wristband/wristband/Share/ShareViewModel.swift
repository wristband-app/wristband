//
//  ShareViewModel.swift
//  wristband
//
//  State for the Share screen: the sticker, the photo behind it, the rendered image, and toasts.
//  Only the current image is held (each 1080×1920 bitmap is about 8 MB).
//

import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

@Observable
final class ShareViewModel {

    typealias Renderer = @MainActor (ShareContent) -> SharedStoryImage?

    private(set) var content: ShareContent
    /// The full story image, ready for the share sheet or Photos.
    private(set) var image: SharedStoryImage?
    var toast: WBToastContent?
    var pickerItem: PhotosPickerItem?
    private var isSaving = false

    var layouts: [ShareLayout] { ShareLayout.available(for: content.wristband, bands: content.bands) }
    var layout: ShareLayout {
        get { content.layout }
        set {
            guard newValue != content.layout else { return }
            content.layout = newValue
            image = renderer(content)
        }
    }

    private let renderer: Renderer
    private let copyToPasteboard: (Data) -> Void
    private let photoSaver: any PhotoSaving

    init(
        content: ShareContent,
        renderer: @escaping Renderer = { ShareRenderer.render($0) },
        copyToPasteboard: @escaping (Data) -> Void = {
            UIPasteboard.general.setData($0, forPasteboardType: UTType.png.identifier)
        },
        photoSaver: any PhotoSaving = PhotoLibrarySaver()
    ) {
        self.content = content
        self.renderer = renderer
        self.copyToPasteboard = copyToPasteboard
        self.photoSaver = photoSaver
        image = renderer(content)
    }

    func loadPicked() async {
        guard let item = pickerItem else { return }
        setPhoto(from: try? await item.loadTransferable(type: Data.self))
    }

    /// Shrinks the photo first: a 48 MP original would be about 190 MB in memory.
    func setPhoto(from data: Data?) {
        guard let data, let resized = try? ResizedJPEG.make(
            from: data, maxPixel: 1920, squareCrop: false, maxBytes: .max, qualities: [0.9]
        ), let photo = UIImage(data: resized) else {
            toast = WBToastContent(message: "Couldn't open that photo. Try another one.", variant: .error)
            return
        }
        content.photo = photo
        image = renderer(content)
    }

    /// Copies the sticker alone, on a transparent page.
    func copySticker() {
        var sticker = content
        sticker.isSticker = true
        guard let image = renderer(sticker) else { return }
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
