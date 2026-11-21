//
//  ProfileRemovalGapTests.swift
//  wristbandTests
//
//  F4-04 QA gap tests: restore position, stats recompute, no-op undo, success without rows,
//  toast duration override and swipe metric boundaries.
//

import Testing
import Foundation
import CoreGraphics
@testable import wristband

@MainActor
@Suite("F4-04 QA gaps")
struct ProfileRemovalGapTests {

    private static let utc: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }()

    private func makeModel(
        items: [ProfileWristband]? = nil
    ) async -> (ProfileViewModel, StubWristbandDeleter, StubPendingDiscarder, [ProfileWristband]) {
        let items = items ?? ProfileFixtures.wristbands()
        let reader = StubProfileReader()
        reader.wristbands = .success(items)
        let deleter = StubWristbandDeleter()
        let model = ProfileViewModel(
            reader: reader, deleter: deleter, undoWindow: .seconds(3600),
            voiceOverUndoWindow: .seconds(7200), calendar: Self.utc
        )
        let discarder = StubPendingDiscarder()
        model.pendingWrites = discarder
        await model.load()
        return (model, deleter, discarder, items)
    }

    private func indexInGroup(_ model: ProfileViewModel, _ id: UUID) -> (group: String, index: Int)? {
        for group in model.groups {
            if let i = group.items.firstIndex(where: { $0.id == id }) { return (group.id, i) }
        }
        return nil
    }

    @Test("undo puts a middle row back at its original group and position")
    func undoRestoresMiddleIndex() async {
        let (model, deleter, _, items) = await makeModel()
        let target = items[3]
        let before = indexInGroup(model, target.id)
        #expect(before?.index == 3)

        model.remove(target.id)
        #expect(indexInGroup(model, target.id) == nil)
        model.undo()

        let after = indexInGroup(model, target.id)
        #expect(after?.group == before?.group)
        #expect(after?.index == before?.index)
        #expect(model.wristbands.firstIndex(of: target) == 3)
        #expect(deleter.deletedIDs.isEmpty)
    }

    @Test("undo restores the last row in a different year group")
    func undoRestoresOtherGroup() async {
        let (model, _, _, items) = await makeModel()
        let target = items[9]   // 2025 group
        let before = indexInGroup(model, target.id)
        model.remove(target.id)
        model.undo()
        let after = indexInGroup(model, target.id)
        #expect(after?.group == before?.group)
        #expect(after?.index == before?.index)
    }

    @Test("a failed delete restores the row at its original group position")
    func failedDeleteRestoresPosition() async {
        let (model, deleter, discarder, items) = await makeModel()
        deleter.error = StubWristbandDeleter.StubError()
        let target = items[4]
        let before = indexInGroup(model, target.id)
        model.remove(target.id)
        await model.commitPendingRemoval()
        let after = indexInGroup(model, target.id)
        #expect(after?.group == before?.group)
        #expect(after?.index == before?.index)
        #expect(model.restoredID == target.id)
        #expect(model.toast?.variant == .error)
        #expect(model.toast?.message == "Couldn't remove. Try again.")
        #expect(discarder.discardedEventIDs.isEmpty)
    }

    @Test("a second remove commits the first and the toast then names the second")
    func secondRemoveToastNamesSecond() async {
        let (model, deleter, _, items) = await makeModel()
        model.remove(items[0].id)
        model.remove(items[1].id)
        for _ in 0..<5 { await Task.yield() }
        #expect(deleter.deletedIDs == [items[0].id])
        #expect(model.toast?.message == "\(items[1].event.name) wristband removed")
        #expect(model.removalCount == 2)
        // Only the second can be undone.
        model.undo()
        #expect(model.wristbands.count == 10)
        #expect(model.wristbands.contains { $0.id == items[1].id })
        #expect(!model.wristbands.contains { $0.id == items[0].id })
    }

    @Test("a successful second-slot commit discards the first event's queued write")
    func secondRemoveDiscardsFirst() async {
        let (model, _, discarder, items) = await makeModel()
        model.remove(items[0].id)
        model.remove(items[1].id)
        for _ in 0..<5 { await Task.yield() }
        #expect(discarder.discardedEventIDs == [items[0].event.id])
    }

    @Test("a delete that returns normally (zero rows matched) is a success: no restore, no error toast")
    func zeroRowDeleteIsSuccess() async {
        let (model, deleter, discarder, items) = await makeModel()
        // The stub returns without throwing, exactly what the Supabase client does for 0 rows.
        model.remove(items[5].id)
        await model.commitPendingRemoval()
        #expect(deleter.deletedIDs == [items[5].id])
        #expect(!model.wristbands.contains { $0.id == items[5].id })
        #expect(model.toast == nil)
        #expect(discarder.discardedEventIDs == [items[5].event.id])
    }

    @Test("undo with nothing pending, or after the commit, does nothing")
    func undoNoOp() async {
        let (model, deleter, _, items) = await makeModel()
        model.undo()
        #expect(model.wristbands.count == 11)
        model.remove(items[0].id)
        await model.commitPendingRemoval()
        model.undo()
        #expect(model.wristbands.count == 10)
        #expect(deleter.deletedIDs.count == 1)
    }

    @Test("undo cancels the timer so no delete is sent later")
    func undoCancelsTimer() async {
        let reader = StubProfileReader()
        reader.wristbands = .success(ProfileFixtures.wristbands())
        let deleter = StubWristbandDeleter()
        let model = ProfileViewModel(reader: reader, deleter: deleter, undoWindow: .milliseconds(50), calendar: Self.utc)
        await model.load()
        let id = model.wristbands[0].id
        model.remove(id)
        let task = model.commitTask
        model.undo()
        await task?.value
        try? await Task.sleep(for: .milliseconds(120))
        #expect(deleter.deletedIDs.isEmpty)
        #expect(model.wristbands.contains { $0.id == id })
    }

    @Test("commit is a no-op when nothing is pending (leaving Profile / backgrounding twice)")
    func commitWithNothingPending() async {
        let (model, deleter, _, _) = await makeModel()
        await model.commitPendingRemoval()
        #expect(deleter.deletedIDs.isEmpty)
        #expect(model.toast == nil)
    }

    @Test("commit leaves a refresh-error toast alone (only the Undo toast is cleared)")
    func commitKeepsOtherToast() async {
        let (model, _, _, items) = await makeModel()
        model.remove(items[0].id)
        model.toast = WBToastContent(message: "We couldn't refresh your profile.", variant: .error)
        await model.commitPendingRemoval()
        #expect(model.toast?.message == "We couldn't refresh your profile.")
    }

    @Test("stats and taste cards recompute on remove and revert on undo")
    func statsRecompute() async {
        let (model, _, _, items) = await makeModel()
        let beforeStats = model.stats
        let beforeCards = model.tasteCards
        #expect(beforeStats == ProfileStats(shows: 11, artists: 10, averageText: "8.1", venues: 8))

        model.remove(items[1].id)   // Low Satellites, 7, Starlite Room (shared with Cassette Hearts)
        #expect(model.stats == ProfileStats(shows: 10, artists: 9, averageText: "8.2", venues: 8))

        model.undo()
        #expect(model.stats == beforeStats)
        #expect(model.tasteCards == beforeCards)

        model.remove(items[9].id)   // Moth & Wire, only show at Union Hall
        #expect(model.stats.venues == 7)
        #expect(model.stats.artists == 9)
    }

    @Test("removing one of two same-named events keeps the artist count")
    func duplicateArtistKept() async {
        let (model, _, _, items) = await makeModel()
        model.remove(items[0].id)   // Night Fever 2026; Night Fever 2024 remains
        #expect(model.stats.artists == 10)
    }

    @Test("group subtitle updates on remove and reverts on undo")
    func groupSubtitle() async {
        let (model, _, _, items) = await makeModel()
        let before = model.groups.first { $0.id == "y2026" }?.subtitle
        model.remove(items[0].id)
        let during = model.groups.first { $0.id == "y2026" }?.subtitle
        #expect(during != before)
        #expect(during?.hasPrefix("6 shows") == true)
        model.undo()
        #expect(model.groups.first { $0.id == "y2026" }?.subtitle == before)
    }

    @Test("failed delete reverts stats")
    func failedDeleteRevertsStats() async {
        let (model, deleter, _, items) = await makeModel()
        let before = model.stats
        deleter.error = StubWristbandDeleter.StubError()
        model.remove(items[1].id)
        #expect(model.stats != before)
        await model.commitPendingRemoval()
        #expect(model.stats == before)
    }

    @Test("remove does nothing before the profile has loaded")
    func removeBeforeLoad() async {
        let model = ProfileViewModel(reader: StubProfileReader(), deleter: StubWristbandDeleter(), calendar: Self.utc)
        model.remove(UUID())
        #expect(model.removalCount == 0)
        #expect(model.toast == nil)
    }
}

@Suite("F4-04 toast duration and swipe metrics")
struct ToastDurationAndMetricsTests {

    @Test("duration defaults to nil so each variant keeps its own dismiss time")
    func defaultDurationNil() {
        for variant in [WBToastContent.Variant.success, .error, .undo] {
            let c = WBToastContent(message: "m", variant: variant)
            #expect(c.duration == nil)
        }
        #expect(WBToastContent.Variant.success.dismissDuration == 4.0)
        #expect(WBToastContent.Variant.error.dismissDuration == 6.0)
        #expect(WBToastContent.Variant.undo.dismissDuration == 5.0)
    }

    @Test("duration override is stored and not part of equality")
    func durationOverride() {
        let a = WBToastContent(message: "m", variant: .undo, actionTitle: "Undo", duration: 10)
        #expect(a.duration == 10)
        var b = a
        #expect(a == b)
        b = WBToastContent(message: "m", variant: .undo, actionTitle: "Undo", duration: 5)
        #expect(b.duration == 5)
    }

    private let rowWidth: CGFloat = 350
    private let reveal: CGFloat = 88
    private func outcome(_ o: CGFloat, _ v: CGFloat = 0, row: CGFloat = 350, reveal r: CGFloat = 88) -> SwipeOutcome {
        SwipeToDeleteMetrics.outcome(offset: o, velocity: v, rowWidth: row, revealWidth: r)
    }

    @Test("constants match the spec")
    func constants() {
        #expect(SwipeToDeleteMetrics.decelerationRate == 0.998)
        #expect(SwipeToDeleteMetrics.fullSwipeFraction == 0.6)
    }

    @Test("open threshold is inclusive at half the reveal width")
    func openBoundary() {
        #expect(outcome(-44) == .open)
        #expect(outcome(-43.9) == .close)
    }

    @Test("delete threshold is inclusive at 60% of the row width")
    func deleteBoundary() {
        #expect(outcome(-210) == .delete)
        #expect(outcome(-209.9) == .open)
    }

    @Test("no drag and no velocity closes")
    func zero() { #expect(outcome(0) == .close) }

    @Test("momentum: projection adds velocity/1000 * rate/(1-rate)")
    func momentumValue() {
        // 0.998 / 0.002 = 499 per 1000 pt/s
        let p = SwipeToDeleteMetrics.projectedOffset(offset: 0, velocity: -1000)
        #expect(abs(p - (-499)) < 0.001)
        #expect(abs(SwipeToDeleteMetrics.projectedOffset(offset: -10, velocity: 500) - 239.5) < 0.001)
    }

    @Test("a moderate flick from rest opens but does not delete")
    func moderateFlickOpens() {
        // -400 pt/s from rest projects to -199.6: past reveal/2, short of 210.
        #expect(outcome(0, -400) == .open)
    }

    @Test("a right flick on a half-dragged row closes")
    func rightFlickCloses() { #expect(outcome(-100, 600) == .close) }

    @Test("a fast left flick on an already open row deletes")
    func leftFlickOnOpenDeletes() { #expect(outcome(-88, -800) == .delete) }

    @Test("thresholds scale with a wider reveal (Dynamic Type) and a narrower row")
    func scaledReveal() {
        #expect(outcome(-60, row: 350, reveal: 160) == .close)   // 60 < 80
        #expect(outcome(-80, row: 350, reveal: 160) == .open)
        #expect(outcome(-130, row: 200, reveal: 88) == .delete)  // 0.6 * 200 = 120
    }
}
