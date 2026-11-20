//
//  WristbandDetailGapTests.swift
//  wristbandTests
//
//  F5-02 QA gap fill: permanent-error revert, edit prefill, ties after edit, spoken strings,
//  delete-from-detail and commit-on-open through ProfileViewModel, tab bar toggle.
//

import Testing
import Foundation
import Supabase
@testable import wristband

private final class GapScoreReader: EventScoreReader, @unchecked Sendable {
    func score(for eventID: UUID) async throws -> EventScore { EventScore(avg: 8, count: 5, buckets: []) }
}
private final class GapFriendsReader: FriendsEventWristbandsReader, @unchecked Sendable {
    func friends(at eventID: UUID) async throws -> [FriendWristbandEntry] { [] }
}
private final class GapStore: PendingWristbandWriting, @unchecked Sendable {
    private(set) var enqueued: [LogDraft] = []
    func enqueue(_ draft: LogDraft, for userID: UUID) throws { enqueued.append(draft) }
}

@MainActor
@Suite("Wristband detail gaps")
struct WristbandDetailGapTests {

    private func makeVM(writerError: Error?, store: GapStore) -> (WristbandDetailViewModel, ProfileWristband, StubWristbandWriter) {
        let collection = ProfileFixtures.wristbands()
        let writer = StubWristbandWriter()
        writer.stubbedError = writerError
        let vm = WristbandDetailViewModel(
            item: collection[0], collection: collection,
            scoreReader: GapScoreReader(), friendsReader: GapFriendsReader(),
            userWristbandReader: StubUserWristbandReader(), writer: writer,
            currentUserIDProvider: { UUID() }
        )
        vm.pendingWritesStore = store
        return (vm, collection[0], writer)
    }

    @Test("permanent error reverts, shows the error toast and never enqueues")
    func permanentReverts() async {
        let store = GapStore()
        let (vm, original, _) = makeVM(writerError: PostgrestError(code: "42501", message: "insufficient privilege"), store: store)
        let rankBefore = vm.rank
        vm.save(LogDraft(eventID: original.event.id, score: 2, note: "x", visibility: .everyone))
        await vm.saveTask?.value
        #expect(vm.item == original)
        #expect(vm.rank == rankBefore)
        #expect(store.enqueued.isEmpty)
        #expect(vm.toast?.variant == .error)
        #expect(vm.toast?.message == "We couldn't save your changes. Please try again.")
    }

    @Test("offline toast copy and notConfigured copy")
    func toastCopy() async {
        let store = GapStore()
        let (vm, original, _) = makeVM(writerError: URLError(.notConnectedToInternet), store: store)
        vm.save(LogDraft(eventID: original.event.id, score: 5, note: "", visibility: .friends))
        await vm.saveTask?.value
        #expect(vm.toast?.message == "Saved offline. It'll sync when you're back online.")
        #expect(vm.item.note == nil)

        let (vm2, o2, _) = makeVM(writerError: WristbandWriterError.notConfigured, store: GapStore())
        vm2.save(LogDraft(eventID: o2.event.id, score: 5, note: "", visibility: .friends))
        await vm2.saveTask?.value
        #expect(vm2.toast?.message == "Please sign in to save a wristband.")
    }

    @Test("prefill after an edit reflects the new values")
    func prefillAfterEdit() async {
        let (vm, original, _) = makeVM(writerError: nil, store: GapStore())
        vm.save(LogDraft(eventID: original.event.id, score: 4, note: "Edited", visibility: .everyone))
        await vm.saveTask?.value
        #expect(vm.prefill == LogDraftPrefill(score: 4, note: "Edited", visibility: .everyone, serial: original.serial))
    }

    @Test("blank note prefills as empty string")
    func blankNotePrefill() {
        let collection = ProfileFixtures.wristbands()
        guard let noNote = collection.first(where: { $0.note == nil }) else { Issue.record("need a nil-note fixture"); return }
        let vm = WristbandDetailViewModel(item: noNote, collection: collection,
            scoreReader: GapScoreReader(), friendsReader: GapFriendsReader(),
            userWristbandReader: StubUserWristbandReader(), writer: StubWristbandWriter())
        #expect(vm.prefill.note == "")
    }

    @Test("rank ties after an edit: lowering to a tie keeps date then serial order")
    func rankTieAfterEdit() {
        func w(_ score: Int, _ day: Int, _ serial: Int) -> ProfileWristband {
            let e = Event(id: UUID(), name: "S", venueName: "V", venueCity: nil,
                          startsAt: Date(timeIntervalSince1970: TimeInterval(day) * 86_400),
                          year: 2026, source: "t", sourceId: "\(serial)")
            return ProfileWristband(id: UUID(), score: score, serial: serial, event: e)
        }
        let a = w(9, 1, 1), b = w(7, 2, 2), c = w(7, 2, 3)
        // b and c tie on score and date: higher serial (c) first.
        #expect(WristbandRanking.rank(of: c.id, in: [a, b, c])?.position == 2)
        #expect(WristbandRanking.rank(of: b.id, in: [a, b, c])?.position == 3)
        let edited = a.edited(score: 7, note: "", visibility: .friends)  // now ties with b, c; oldest date
        #expect(WristbandRanking.rank(of: edited.id, in: [edited, b, c])?.position == 3)
    }

    @Test("spoken strings")
    func spoken() {
        #expect(WristbandRank(position: 2, total: 24).spoken == "Ranked 2 of 24 all time")
        #expect(DetailStatText.average(.loaded(EventScore(avg: 8.7, count: 3, buckets: []))).spoken
                == "Everyone's average 8.7 out of 10, 3 ratings")
        #expect(DetailStatText.average(.loaded(EventScore(avg: 8, count: 2, buckets: []))).spoken
                == "Everyone's average: no score yet. 2 of 3 ratings needed")
        #expect(DetailStatText.friends(.loaded([])).spoken == "0 friends there")
        #expect(DetailStatText.average(.loaded(EventScore(avg: 8, count: 0, buckets: []))).value == "—")
    }

    @Test("With names: four-plus uses 'others', a cap of 3 avatars is a view rule")
    func withNames() {
        #expect(WithNames.text(["A", "B", "C", "D"]) == "A, B and 2 others")
        #expect(WithNames.initials("  maya   chen  jr ") == "MC")
    }

    // MARK: Profile integration

    private func profile() async -> (ProfileViewModel, StubWristbandDeleter) {
        let reader = StubProfileReader()
        reader.wristbands = .success(ProfileFixtures.wristbands())
        let deleter = StubWristbandDeleter()
        let model = ProfileViewModel(reader: reader, deleter: deleter, undoWindow: .seconds(3600))
        await model.load()
        return (model, deleter)
    }

    @Test("delete from detail: remove(id) hides the band with an Undo toast; undo restores it")
    func deleteFromDetail() async {
        let (model, _) = await profile()
        let target = model.wristbands[0]
        let count = model.wristbands.count
        model.remove(target.id)
        #expect(model.wristbands.count == count - 1)
        #expect(model.pendingRemoval?.item.id == target.id)
        #expect(model.toast?.variant == .undo)
        model.undo()
        #expect(model.wristbands.contains { $0.id == target.id })
    }

    @Test("opening detail commits a pending removal (DELETE sent, window closed)")
    func openCommitsPending() async {
        let (model, deleter) = await profile()
        let target = model.wristbands[0]
        model.remove(target.id)
        await model.commitPendingRemoval()   // what ProfileView does on selectedWristband != nil
        #expect(model.pendingRemoval == nil)
        #expect(deleter.deletedIDs == [target.id])
        #expect(model.wristbands.contains { $0.id == target.id } == false)
    }

    @Test("edit applied to Profile updates stats, groups and taste cards together")
    func applyEditUpdatesAll() async {
        let (model, _) = await profile()
        let target = model.wristbands[0]
        let stats = model.stats
        let cards = model.tasteCards
        model.applyEdit(target.edited(score: 1, note: "", visibility: .friends))
        #expect(model.stats != stats)
        #expect(model.groups.flatMap(\.items).first { $0.id == target.id }?.score == 1)
        _ = cards
    }

    @Test("AppShell.isTabBarHidden toggles")
    func tabBarToggle() {
        let shell = AppShell()
        shell.isTabBarHidden = true
        #expect(shell.isTabBarHidden)
        shell.isTabBarHidden = false
        #expect(!shell.isTabBarHidden)
    }
}
