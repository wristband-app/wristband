//
//  ProfileRemovalTests.swift
//  wristbandTests
//
//  F4-04: remove, undo, delayed commit, failure and refresh filtering.
//

import Testing
import Foundation
@testable import wristband

final class StubWristbandDeleter: WristbandDeleter, @unchecked Sendable {
    struct StubError: Error {}

    private(set) var deletedIDs: [UUID] = []
    var error: Error?
    /// When set, `delete` waits for `release()` before returning.
    private var gate: CheckedContinuation<Void, Never>?
    var isGated = false

    func delete(wristbandID: UUID) async throws {
        deletedIDs.append(wristbandID)
        // Like the real PostgREST builder, which checks cancellation before sending.
        try Task.checkCancellation()
        if isGated { await withCheckedContinuation { gate = $0 } }
        if let error { throw error }
    }

    func release() {
        gate?.resume()
        gate = nil
    }
}

@MainActor
final class StubPendingDiscarder: PendingWristbandDiscarding {
    private(set) var discardedEventIDs: [UUID] = []
    func discard(eventID: UUID) { discardedEventIDs.append(eventID) }
}

@MainActor
@Suite("ProfileViewModel removal")
struct ProfileRemovalTests {

    private static let utc: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }()

    private struct Rig {
        let model: ProfileViewModel
        let deleter: StubWristbandDeleter
        let discarder: StubPendingDiscarder
        let items: [ProfileWristband]
    }

    private func makeRig(
        items: [ProfileWristband]? = nil,
        undoWindow: Duration = .seconds(3600),
        voiceOverUndoWindow: Duration = .seconds(7200)
    ) async -> Rig {
        let items = items ?? ProfileFixtures.wristbands()
        let reader = StubProfileReader()
        reader.wristbands = .success(items)
        let deleter = StubWristbandDeleter()
        let model = ProfileViewModel(
            reader: reader, deleter: deleter, undoWindow: undoWindow,
            voiceOverUndoWindow: voiceOverUndoWindow, calendar: Self.utc
        )
        let discarder = StubPendingDiscarder()
        model.pendingWrites = discarder
        await model.load()
        return Rig(model: model, deleter: deleter, discarder: discarder, items: items)
    }

    @Test("remove hides the row, updates stats and shows the Undo toast without calling the server")
    func removeHidesRow() async {
        let rig = await makeRig()
        let target = rig.items[1]
        let before = rig.model.groups

        rig.model.remove(target.id)

        #expect(rig.model.wristbands.count == 10)
        #expect(rig.model.stats.shows == 10)
        #expect(rig.model.groups != before)
        #expect(rig.model.removalCount == 1)
        #expect(rig.model.toast?.actionTitle == "Undo")
        #expect(rig.model.toast?.variant == .undo)
        #expect(rig.model.toast?.message == "\(target.event.name) wristband removed")
        #expect(rig.deleter.deletedIDs.isEmpty)
    }

    @Test("undo restores the same wristbands and groups with no network call")
    func undoRestores() async {
        let rig = await makeRig()
        let originalWristbands = rig.model.wristbands
        let originalGroups = rig.model.groups

        rig.model.remove(rig.items[1].id)
        rig.model.undo()

        #expect(rig.model.wristbands == originalWristbands)
        #expect(rig.model.groups == originalGroups)
        #expect(rig.model.toast == nil)
        #expect(rig.model.restoredID == rig.items[1].id)
        #expect(rig.deleter.deletedIDs.isEmpty)
    }

    @Test("the toast action calls undo")
    func toastActionUndoes() async {
        let rig = await makeRig()
        rig.model.remove(rig.items[0].id)
        rig.model.toast?.action?()
        #expect(rig.model.wristbands.count == 11)
        #expect(rig.model.pendingRemoval == nil)
    }

    @Test("commitPendingRemoval deletes once, clears the slot and discards the queued write")
    func commitDeletes() async {
        let rig = await makeRig()
        let target = rig.items[2]
        rig.model.remove(target.id)

        await rig.model.commitPendingRemoval()

        #expect(rig.deleter.deletedIDs == [target.id])
        #expect(rig.model.pendingRemoval == nil)
        #expect(rig.model.toast == nil)
        #expect(rig.discarder.discardedEventIDs == [target.event.id])
        await rig.model.commitPendingRemoval()
        #expect(rig.deleter.deletedIDs.count == 1)
    }

    @Test("a failed delete restores the row in place and shows the error toast")
    func failedDeleteRestores() async {
        let rig = await makeRig()
        let originalWristbands = rig.model.wristbands
        rig.deleter.error = StubWristbandDeleter.StubError()
        rig.model.remove(rig.items[3].id)

        await rig.model.commitPendingRemoval()

        #expect(rig.model.wristbands == originalWristbands)
        #expect(rig.model.toast?.message == "Couldn't remove. Try again.")
        #expect(rig.model.toast?.variant == .error)
        #expect(rig.discarder.discardedEventIDs.isEmpty)
    }

    @Test("the timer commits when the undo window ends")
    func timerCommits() async {
        let rig = await makeRig(undoWindow: .zero)
        rig.model.remove(rig.items[0].id)
        await rig.model.commitTask?.value
        #expect(rig.deleter.deletedIDs == [rig.items[0].id])
    }

    @Test("the timer path deletes without restoring the row or showing an error")
    func timerPathSucceeds() async {
        let rig = await makeRig(undoWindow: .zero)
        rig.model.remove(rig.items[0].id)
        await rig.model.commitTask?.value
        for _ in 0..<5 { await Task.yield() }

        #expect(rig.deleter.deletedIDs == [rig.items[0].id])
        #expect(rig.model.wristbands.count == 10)
        #expect(rig.model.toast?.variant != .error)
        #expect(rig.discarder.discardedEventIDs == [rig.items[0].event.id])
    }

    @Test("a stale fetch after a confirmed delete does not bring the row back")
    func staleFetchAfterDelete() async {
        let rig = await makeRig()
        rig.model.remove(rig.items[0].id)
        await rig.model.commitPendingRemoval()
        await rig.model.refresh()
        #expect(rig.model.wristbands.count == 10)
    }

    @Test("removing a second wristband commits the first straight away")
    func singleSlot() async {
        let rig = await makeRig()
        rig.model.remove(rig.items[0].id)
        rig.model.remove(rig.items[1].id)
        for _ in 0..<5 { await Task.yield() }

        #expect(rig.deleter.deletedIDs == [rig.items[0].id])
        #expect(rig.model.pendingRemoval?.item.id == rig.items[1].id)
        #expect(rig.model.wristbands.count == 9)
    }

    @Test("a refresh during the window does not bring the row back")
    func refreshDuringWindow() async {
        let rig = await makeRig()
        rig.model.remove(rig.items[0].id)
        await rig.model.refresh()
        #expect(rig.model.wristbands.count == 10)
        #expect(!rig.model.wristbands.contains { $0.id == rig.items[0].id })
    }

    @Test("a refresh while the delete is in flight does not bring the row back; failure restores it once")
    func refreshWhileInFlight() async {
        let rig = await makeRig()
        rig.deleter.isGated = true
        rig.deleter.error = StubWristbandDeleter.StubError()
        rig.model.remove(rig.items[0].id)
        let commit = Task { await rig.model.commitPendingRemoval() }
        for _ in 0..<5 { await Task.yield() }

        await rig.model.refresh()
        #expect(rig.model.wristbands.count == 10)

        rig.deleter.release()
        await commit.value
        #expect(rig.model.wristbands.filter { $0.id == rig.items[0].id }.count == 1)
        #expect(rig.model.wristbands.count == 11)
    }

    @Test("remove ignores unknown ids and the pending id")
    func removeIgnoresInvalid() async {
        let rig = await makeRig()
        rig.model.remove(UUID())
        #expect(rig.model.removalCount == 0)
        rig.model.remove(rig.items[0].id)
        rig.model.remove(rig.items[0].id)
        #expect(rig.model.removalCount == 1)
    }

    @Test("removing the last wristband empties the list and undo brings it back")
    func removeLast() async {
        let rig = await makeRig(items: [ProfileFixtures.wristbands()[0]])
        rig.model.remove(rig.items[0].id)
        #expect(rig.model.isEmpty)
        rig.model.undo()
        #expect(!rig.model.isEmpty)
    }

    @Test("toggle and grouping changes clear restoredID")
    func restoredIDClears() async {
        let rig = await makeRig()
        rig.model.remove(rig.items[0].id)
        rig.model.undo()
        #expect(rig.model.restoredID != nil)
        rig.model.toggle("y2026")
        #expect(rig.model.restoredID == nil)

        rig.model.remove(rig.items[0].id)
        rig.model.undo()
        rig.model.grouping = .venue
        #expect(rig.model.restoredID == nil)
    }

    @Test("an open stack stays open through remove and undo")
    func stackStaysOpen() async {
        let rig = await makeRig()
        rig.model.toggle("y2026")
        rig.model.remove(rig.items[1].id)
        #expect(rig.model.isExpanded("y2026"))
        rig.model.undo()
        #expect(rig.model.isExpanded("y2026"))
    }

    @Test("the undo window is 5s normally and 10s with VoiceOver running")
    func voiceOverExtendsWindow() async {
        let rig = await makeRig(undoWindow: .seconds(5), voiceOverUndoWindow: .seconds(10))
        #expect(rig.model.currentUndoWindow == .seconds(5))

        rig.model.isVoiceOverRunning = true
        #expect(rig.model.currentUndoWindow == .seconds(10))

        rig.model.remove(rig.items[0].id)
        #expect(rig.model.toast?.duration == 10)
    }
}
