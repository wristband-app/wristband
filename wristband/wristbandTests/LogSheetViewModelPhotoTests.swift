//
//  LogSheetViewModelPhotoTests.swift
//  wristbandTests
//
//  DF-2c: picker state of the Log sheet view model.
//

import Testing
import Foundation
@testable import wristband

private struct ProcessError: Error {}

@MainActor
@Suite("LogSheetViewModel photos")
struct LogSheetViewModelPhotoTests {

    private func existing(_ position: Int) -> WristbandPhoto {
        WristbandPhoto(id: UUID(), wristbandID: UUID(), path: "p\(position)", position: position)
    }

    private func viewModel(_ processor: @escaping @Sendable (Data) throws -> Data = { _ in Data([9]) }) -> LogSheetViewModel {
        LogSheetViewModel(processor: processor)
    }

    @Test("a new view model has four free slots and is editable")
    func fresh() {
        let vm = viewModel()
        #expect(vm.remainingPhotoSlots == 4)
        #expect(vm.photosEditable)
        #expect(vm.makePhotoChanges().isEmpty)
    }

    @Test("only processor output reaches the changes")
    func processorOutput() async {
        let vm = viewModel()
        await vm.add(photoData: [Data([1]), Data([2])])
        #expect(vm.makePhotoChanges().added == [Data([9]), Data([9])])
    }

    @Test("six inputs with four free keep four")
    func capped() async {
        let vm = viewModel()
        await vm.add(photoData: Array(repeating: Data([1]), count: 6))
        #expect(vm.photoCount == 4)
        #expect(vm.remainingPhotoSlots == 0)
    }

    @Test("Collect is blocked while pick is still loading")
    func busyDuringLoad() async {
        let vm = viewModel()
        var duringLoad: [Bool] = []
        await vm.pick(loaders: [{ duringLoad.append(vm.canCollect); return Data([1]) }])
        #expect(duringLoad == [false])
        #expect(vm.canCollect)
        #expect(vm.newPhotos.count == 1)
    }

    @Test("an overlapping pick is ignored and photos never exceed four")
    func overlappingPick() async {
        let vm = viewModel()
        let loader: () async -> Data? = { Data([1]) }
        async let first: Void = vm.pick(loaders: Array(repeating: loader, count: 3))
        async let second: Void = vm.pick(loaders: Array(repeating: loader, count: 3))
        _ = await (first, second)
        #expect(vm.newPhotos.count <= LogSheetViewModel.maxPhotos)
        #expect(vm.canCollect)
    }

    @Test("a failing item sets the error, a later success clears it")
    func errorLine() async {
        let vm = viewModel { data in
            if data == Data([0]) { throw ProcessError() }
            return data
        }
        await vm.add(photoData: [Data([1]), Data([0]), Data([2])])
        #expect(vm.newPhotos.count == 2)
        #expect(vm.photoError != nil)
        await vm.add(photoData: [Data([3])])
        #expect(vm.photoError == nil)
    }

    @Test("prefill seeds kept photos, nil makes the field read-only")
    func prefill() {
        let photos = [existing(0), existing(1)]
        let seeded = LogSheetViewModel(prefill: LogDraftPrefill(score: 5, note: "", visibility: .friends, serial: nil, photos: photos))
        #expect(seeded.keptPhotos == photos)
        let readOnly = LogSheetViewModel(prefill: LogDraftPrefill(score: 5, note: "", visibility: .friends, serial: nil, photos: nil))
        #expect(!readOnly.photosEditable)
    }

    @Test("removing moves existing to removed and frees a slot; new photos just drop")
    func removal() async throws {
        let photo = existing(0)
        let vm = LogSheetViewModel(
            prefill: LogDraftPrefill(score: 5, note: "", visibility: .friends, serial: nil, photos: [photo]),
            processor: { $0 }
        )
        vm.remove(existing: photo)
        #expect(vm.removedPhotos == [photo])
        #expect(vm.remainingPhotoSlots == 4)
        await vm.add(photoData: [Data([1])])
        let added = try #require(vm.newPhotos.first)
        vm.remove(newPhotoID: added.id)
        #expect(vm.newPhotos.isEmpty)
        #expect(vm.makePhotoChanges() == LogPhotoChanges(removed: [photo]))
    }
}
