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
}
