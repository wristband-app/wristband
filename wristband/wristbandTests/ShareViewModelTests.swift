//
//  ShareViewModelTests.swift
//  wristbandTests
//
//  F8-01: selection re-renders, copy, save toasts, and nil-image no-ops, with fakes.
//

import Testing
import Foundation
import UIKit
@testable import wristband

@MainActor
@Suite("ShareViewModel")
struct ShareViewModelTests {

    private let band = Wristband(eventName: "Night Fever", venueName: "Rogers Place", date: .now, score: 9, serial: 24)

    private final class RenderLog {
        var layouts: [ShareLayout] = []
        var stickers: [Bool] = []
        var photos: [Bool] = []
    }

    private struct FakeSaver: PhotoSaving {
        var error: (any Error)?
        func savePNG(_ data: Data) async throws { if let error { throw error } }
    }

    private struct OtherError: Error {}

    private func makeModel(
        renders: RenderLog? = nil,
        image: Bool = true,
        saver: FakeSaver? = nil,
        pasted: @escaping (Data) -> Void = { _ in }
    ) -> ShareViewModel {
        let renders = renders ?? RenderLog()
        let saver = saver ?? FakeSaver()
        return ShareViewModel(
            content: ShareContent(wristband: band),
            renderer: { content in
                renders.layouts.append(content.layout)
                renders.stickers.append(content.isSticker)
                renders.photos.append(content.photo != nil)
                return image ? SharedStoryImage(data: Data([1, 2, 3]), uiImage: UIImage(), eventName: content.wristband.eventName) : nil
            },
            copyToPasteboard: pasted,
            photoSaver: saver
        )
    }

    @Test("init renders the band sticker once")
    func initRenders() {
        let renders = RenderLog()
        let model = makeModel(renders: renders)
        #expect(model.layout == .band)
        #expect(renders.layouts == [.band])
        #expect(model.image != nil)
    }

    @Test("select re-renders with the new layout, but not for the same layout")
    func selectRenders() {
        let renders = RenderLog()
        let model = makeModel(renders: renders)
        model.layout = .score
        model.layout = .score
        #expect(model.layout == .score)
        #expect(renders.layouts == [.band, .score])
    }

    @Test("copySticker hands a transparent PNG to the pasteboard and shows the toast")
    func copy() {
        var pasted: Data?
        let renders = RenderLog()
        let model = makeModel(renders: renders, pasted: { pasted = $0 })
        model.copySticker()
        #expect(pasted == Data([1, 2, 3]))
        #expect(renders.stickers == [false, true])
        #expect(model.toast?.message == "Copied. Paste it into your story.")
        #expect(model.toast?.variant == .success)
    }

    @Test("a picked photo goes behind the sticker; an unreadable one says so")
    func photo() {
        let renders = RenderLog()
        let model = makeModel(renders: renders)
        model.setPhoto(from: UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).pngData { $0.fill(CGRect(x: 0, y: 0, width: 4, height: 4)) })
        #expect(renders.photos == [false, true])
        model.setPhoto(from: Data([0]))
        #expect(renders.photos == [false, true])
        #expect(model.toast?.variant == .error)
    }

    @Test("save success")
    func saveSuccess() async {
        let model = makeModel()
        await model.save()
        #expect(model.toast?.message == "Saved to Photos.")
        #expect(model.toast?.variant == .success)
    }

    @Test("save denied")
    func saveDenied() async {
        let model = makeModel(saver: FakeSaver(error: PhotoSaveError.denied))
        await model.save()
        #expect(model.toast?.message == "Couldn't save. Allow Photos access in Settings.")
        #expect(model.toast?.variant == .error)
    }

    @Test("save other error")
    func saveFailure() async {
        let model = makeModel(saver: FakeSaver(error: OtherError()))
        await model.save()
        #expect(model.toast?.message == "Couldn't save. Try again.")
        #expect(model.toast?.variant == .error)
    }

    @Test("copy and save do nothing without an image")
    func nilImage() async {
        var pasted = false
        let model = makeModel(image: false, pasted: { _ in pasted = true })
        model.copySticker()
        await model.save()
        #expect(!pasted)
        #expect(model.toast == nil)
    }
}
