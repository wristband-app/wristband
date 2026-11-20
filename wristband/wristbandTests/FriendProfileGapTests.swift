//
//  FriendProfileGapTests.swift
//  wristbandTests
//
//  F7-05 QA gap fill: unfollow direction, hidden-row privacy, and the ProfileStatBand refactor.
//

import Testing
import Foundation
@testable import wristband

@MainActor
@Suite("FriendProfile gaps")
struct FriendProfileGapTests {

    @Test("a refresh that sees fewer wristbands (after unfollow) drops shows and in common")
    func refreshAfterUnfollow() async {
        let reader = StubFriendProfileReader()
        reader.theirs = .success(FriendFixtures.wristbands())
        reader.mine = .success(ProfileFixtures.wristbands())
        let model = FriendProfileViewModel(friend: FriendFixtures.ref, reader: reader)
        await model.load()
        #expect(model.stats.inCommon == 4)
        reader.theirs = .success(Array(FriendFixtures.wristbands().suffix(1)))
        await model.refresh()
        #expect(model.stats.shows == 1)
        #expect(model.stats.inCommon == 0)
        #expect(model.common.isEmpty)
    }

    @Test("a failed first load shows no content and no toast; retry after not found stays not found")
    func failedFirstLoadNoToast() async {
        let reader = StubFriendProfileReader()
        reader.theirs = .failure(StubFriendProfileReader.StubError())
        let model = FriendProfileViewModel(friend: FriendFixtures.ref, reader: reader)
        await model.load()
        #expect(model.state == .failed)
        #expect(model.toast == nil)
        reader.theirs = .success([])
        reader.profile = .success(nil)
        await model.retry()
        #expect(model.state == .notFound)
    }

    @Test("ProfileStatBand.cells(for:) keeps Profile's four cells, labels and spoken text")
    func profileCellsUnchanged() {
        let cells = ProfileStatBand.cells(for: ProfileStats(shows: 1, artists: 2, averageText: "8.1", venues: 1))
        #expect(cells.map(\.label) == ["shows", "artists", "average", "venues"])
        #expect(cells.map(\.value) == ["1", "2", "8.1", "1"])
        #expect(cells.map(\.spoken) == ["1 show", "2 artists", "Average score 8.1", "1 venue"])
        #expect(cells.allSatisfy { !$0.isHighlighted })
    }

    @Test("ProfileStatBand.cells(for:) says No average yet for a dash")
    func profileCellsNoAverage() {
        let cells = ProfileStatBand.cells(for: ProfileStats(shows: 0, artists: 0, averageText: "–", venues: 0))
        #expect(cells[2].spoken == "No average yet")
        #expect(cells[0].spoken == "0 shows")
    }
}
