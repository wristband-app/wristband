//
//  FriendProfileViewModelTests.swift
//  wristbandTests
//
//  F7-05: load / refresh / retry / not found, with a stub reader.
//

import Testing
import Foundation
@testable import wristband

@MainActor
@Suite("FriendProfileViewModel")
struct FriendProfileViewModelTests {

    private func makeModel(_ reader: StubFriendProfileReader) -> FriendProfileViewModel {
        FriendProfileViewModel(friend: FriendFixtures.ref, reader: reader)
    }

    private func loadedReader() -> StubFriendProfileReader {
        let reader = StubFriendProfileReader()
        reader.theirs = .success(FriendFixtures.wristbands())
        reader.mine = .success(ProfileFixtures.wristbands())
        return reader
    }

    @Test("the header is seeded from the ref before load")
    func seeded() {
        let model = makeModel(loadedReader())
        #expect(model.state == .loading)
        #expect(model.header.name == "Maya Chen")
        #expect(model.header.handle == "@mayac")
        #expect(model.header.city == nil)
    }

    @Test("load success derives common and stats and takes the loaded header")
    func loadSuccess() async {
        let model = makeModel(loadedReader())
        await model.load()
        #expect(model.state == .loaded)
        #expect(model.header.city == "Edmonton")
        #expect(model.stats.shows == 5)
        #expect(model.stats.inCommon == 4)
        #expect(model.common.count == 4)
    }

    @Test("a missing profile row is not found")
    func notFound() async {
        let reader = loadedReader()
        reader.profile = .success(nil)
        let model = makeModel(reader)
        await model.load()
        #expect(model.state == .notFound)
    }

    @Test("theirs failing fails the screen")
    func theirsFailure() async {
        let reader = loadedReader()
        reader.theirs = .failure(StubFriendProfileReader.StubError())
        let model = makeModel(reader)
        await model.load()
        #expect(model.state == .failed)
    }

    @Test("mine failing fails the screen")
    func mineFailure() async {
        let reader = loadedReader()
        reader.mine = .failure(StubFriendProfileReader.StubError())
        let model = makeModel(reader)
        await model.load()
        #expect(model.state == .failed)
    }

    @Test("a refresh failure while loaded keeps the content and toasts")
    func refreshFailureKeepsContent() async {
        let reader = loadedReader()
        let model = makeModel(reader)
        await model.load()
        reader.theirs = .failure(StubFriendProfileReader.StubError())
        await model.refresh()
        #expect(model.state == .loaded)
        #expect(model.wristbands.count == 5)
        #expect(model.toast?.message == "We couldn't refresh this profile.")
    }

    @Test("retry from failed loads")
    func retryRecovers() async {
        let reader = loadedReader()
        reader.theirs = .failure(StubFriendProfileReader.StubError())
        let model = makeModel(reader)
        await model.load()
        #expect(model.state == .failed)
        reader.theirs = .success(FriendFixtures.wristbands())
        await model.retry()
        #expect(model.state == .loaded)
    }

    @Test("a refresh that sees more wristbands (after a follow) updates shows and in common")
    func refreshAfterFollow() async {
        let reader = loadedReader()
        let all = FriendFixtures.wristbands()
        reader.theirs = .success(Array(all.suffix(1))) // only the public, non-matching one
        let model = makeModel(reader)
        await model.load()
        #expect(model.stats.shows == 1)
        #expect(model.stats.inCommon == 0)
        reader.theirs = .success(all)
        await model.refresh()
        #expect(model.stats.shows == 5)
        #expect(model.stats.inCommon == 4)
    }

    @Test("a refresh that finds the profile gone becomes not found")
    func refreshNotFound() async {
        let reader = loadedReader()
        let model = makeModel(reader)
        await model.load()
        reader.profile = .success(nil)
        await model.refresh()
        #expect(model.state == .notFound)
    }

    @Test("a second load while the first is running does not fetch again")
    func loadingGuard() async {
        let reader = loadedReader()
        reader.delay = .milliseconds(100)
        let model = makeModel(reader)
        let first = Task { await model.load() }
        while reader.profileCallCount == 0 { await Task.yield() }
        await model.load()
        #expect(reader.profileCallCount == 1)
        await first.value
        #expect(model.state == .loaded)
    }
}

extension FriendProfileViewModelTests {
    @Test("a second load after success keeps the content when the reader now fails (#82)")
    func reappearWhileOfflineKeepsContent() async {
        let reader = loadedReader()
        let model = makeModel(reader)
        await model.load()
        reader.theirs = .failure(StubFriendProfileReader.StubError())
        await model.load()
        #expect(model.state == .loaded)
        #expect(!model.wristbands.isEmpty)
    }
}
