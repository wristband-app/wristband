//
//  ProfileViewModelTests.swift
//  wristbandTests
//
//  F5-01: load / refresh / retry with a stub reader.
//

import Testing
import Foundation
@testable import wristband

@MainActor
@Suite("ProfileViewModel")
struct ProfileViewModelTests {

    private static let utc: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return cal
    }()

    private func makeModel(_ reader: StubProfileReader) -> ProfileViewModel {
        ProfileViewModel(reader: reader, calendar: Self.utc)
    }

    private func loadedReader() -> StubProfileReader {
        let reader = StubProfileReader()
        reader.wristbands = .success(ProfileFixtures.wristbands())
        return reader
    }

    @Test("load success populates header, stats and groups")
    func loadSuccess() async {
        let model = makeModel(loadedReader())
        #expect(model.state == .loading)
        await model.load()
        #expect(model.state == .loaded)
        #expect(model.header == ProfileFixtures.header)
        #expect(model.followCounts == FollowCounts(followers: 86, following: 64))
        #expect(model.stats.shows == 11)
        #expect(model.groups.map(\.title) == ["2026", "2025", "2024"])
    }

    @Test("wristbands failure fails the screen")
    func wristbandsFailure() async {
        let reader = loadedReader()
        reader.wristbands = .failure(StubProfileReader.StubError())
        let model = makeModel(reader)
        await model.load()
        #expect(model.state == .failed)
    }

    @Test("profile failure fails the screen")
    func profileFailure() async {
        let reader = loadedReader()
        reader.header = .failure(StubProfileReader.StubError())
        let model = makeModel(reader)
        await model.load()
        #expect(model.state == .failed)
    }

    @Test("follow-count failure still loads, with the counts hidden")
    func countsFailure() async {
        let reader = loadedReader()
        reader.counts = .failure(StubProfileReader.StubError())
        let model = makeModel(reader)
        await model.load()
        #expect(model.state == .loaded)
        #expect(model.followCounts == nil)
    }

    @Test("failed refresh keeps content and sets the toast")
    func refreshFailureKeepsContent() async {
        let reader = loadedReader()
        let model = makeModel(reader)
        await model.load()
        reader.wristbands = .failure(StubProfileReader.StubError())
        await model.refresh()
        #expect(model.state == .loaded)
        #expect(model.wristbands.count == 11)
        #expect(model.toast?.message == "We couldn't refresh your profile.")
    }

    @Test("failed refresh while failed stays failed")
    func refreshFailureWhileFailed() async {
        let reader = loadedReader()
        reader.wristbands = .failure(StubProfileReader.StubError())
        let model = makeModel(reader)
        await model.load()
        await model.refresh()
        #expect(model.state == .failed)
        #expect(model.toast == nil)
    }

    @Test("retry recovers from failed")
    func retryRecovers() async {
        let reader = loadedReader()
        reader.wristbands = .failure(StubProfileReader.StubError())
        let model = makeModel(reader)
        await model.load()
        reader.wristbands = .success(ProfileFixtures.wristbands())
        await model.retry()
        #expect(model.state == .loaded)
    }

    @Test("isEmpty only when loaded with no wristbands")
    func emptiness() async {
        let model = makeModel(StubProfileReader())
        #expect(!model.isEmpty)
        await model.load()
        #expect(model.isEmpty)
        let full = makeModel(loadedReader())
        await full.load()
        #expect(!full.isEmpty)
    }

    @Test("concurrent refreshes hit the reader once")
    func reentrancy() async {
        let reader = loadedReader()
        reader.delay = .milliseconds(50)
        let model = makeModel(reader)
        async let first: Void = model.refresh()
        async let second: Void = model.refresh()
        _ = await (first, second)
        #expect(reader.wristbandsCallCount == 1)
    }
}

extension ProfileViewModelTests {
    @Test("a second load after success keeps the content when the reader now fails (#82)")
    func reappearWhileOfflineKeepsContent() async {
        let reader = loadedReader()
        let model = makeModel(reader)
        await model.load()
        reader.wristbands = .failure(StubProfileReader.StubError())
        await model.load()
        #expect(model.state == .loaded)
        #expect(!model.wristbands.isEmpty)
    }
}
