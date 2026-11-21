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
            wristband: band,
            renderer: { layout, band in
                renders.layouts.append(layout)
                return image ? SharedStoryImage(data: Data([1, 2, 3]), uiImage: UIImage(), eventName: band.eventName) : nil
            },
            copyToPasteboard: pasted,
            photoSaver: saver
        )
    }

    @Test("init renders the wristband layout once")
    func initRenders() {
        let renders = RenderLog()
        let model = makeModel(renders: renders)
        #expect(model.selected == .wristband)
        #expect(renders.layouts == [.wristband])
        #expect(model.image != nil)
    }

    @Test("select re-renders with the new layout, but not for the same layout")
    func selectRenders() {
        let renders = RenderLog()
        let model = makeModel(renders: renders)
        model.select(.score)
        model.select(.score)
        #expect(model.selected == .score)
        #expect(renders.layouts == [.wristband, .score])
    }

    @Test("copySticker hands the PNG data to the pasteboard and shows the toast")
    func copy() {
        var pasted: Data?
        let model = makeModel(pasted: { pasted = $0 })
        model.copySticker()
        #expect(pasted == Data([1, 2, 3]))
        #expect(model.toast?.message == "Copied. Paste it into your story.")
        #expect(model.toast?.variant == .success)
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
