//
//  WristbandDetailPhotosTests.swift
//  wristbandTests
//
//  DF-2b: the photos section loads on its own and keeps loaded content on a failed refresh.
//

import Testing
import Foundation
@testable import wristband

final class StubPhotoRows: WristbandPhotoRows, @unchecked Sendable {
    var result: Result<[WristbandPhoto], Error> = .success([])
    func photos(wristbandID: UUID) async throws -> [WristbandPhoto] { try result.get() }
}

private struct PhotoRowsError: Error {}

private struct FixedScoreReader: EventScoreReader {
    func score(for eventID: UUID) async throws -> EventScore { EventScore(avg: 8, count: 5, buckets: []) }
}

private struct FixedFriendsReader: FriendsEventWristbandsReader {
    func friends(at eventID: UUID) async throws -> [FriendWristbandEntry] { [] }
}

@MainActor
@Suite("WristbandDetail photos")
struct WristbandDetailPhotosTests {

    private func makeVM(rows: StubPhotoRows) -> WristbandDetailViewModel {
        let collection = ProfileFixtures.wristbands()
        return WristbandDetailViewModel(
            item: collection[0], collection: collection,
            scoreReader: FixedScoreReader(), friendsReader: FixedFriendsReader(),
            userWristbandReader: StubUserWristbandReader(), photoRows: rows, writer: StubWristbandWriter()
        )
    }

    private func photo(_ position: Int) -> WristbandPhoto {
        WristbandPhoto(id: UUID(), wristbandID: UUID(), path: "p\(position)", position: position)
    }

    @Test("starts loading, then loaded with the rows")
    func loaded() async {
        let rows = StubPhotoRows()
        rows.result = .success([photo(0), photo(1)])
        let vm = makeVM(rows: rows)
        if case .loading = vm.photosState {} else { Issue.record("expected loading") }
        await vm.load()
        if case .loaded(let photos) = vm.photosState { #expect(photos.count == 2) } else { Issue.record("expected loaded") }
    }

    @Test("no rows is loaded and empty")
    func empty() async {
        let vm = makeVM(rows: StubPhotoRows())
        await vm.load()
        if case .loaded(let photos) = vm.photosState { #expect(photos.isEmpty) } else { Issue.record("expected loaded") }
    }

    @Test("a failure is unavailable and does not stop the other sections")
    func unavailable() async {
        let rows = StubPhotoRows()
        rows.result = .failure(PhotoRowsError())
        let vm = makeVM(rows: rows)
        await vm.load()
        if case .unavailable = vm.photosState {} else { Issue.record("expected unavailable") }
        #expect(vm.scoreState.isLoaded)
        #expect(vm.friendsState.isLoaded)
    }

    @Test("a failed refresh keeps loaded photos")
    func keepsLoaded() async {
        let rows = StubPhotoRows()
        rows.result = .success([photo(0)])
        let vm = makeVM(rows: rows)
        await vm.load()
        rows.result = .failure(PhotoRowsError())
        await vm.load()
        if case .loaded(let photos) = vm.photosState { #expect(photos.count == 1) } else { Issue.record("expected loaded") }
    }
}
