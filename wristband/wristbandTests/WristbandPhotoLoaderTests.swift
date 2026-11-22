//
//  WristbandPhotoLoaderTests.swift
//  wristbandTests
//
//  DF-2b: the cache is keyed by viewer id and path; concurrent requests share one fetch.
//

import Testing
import Foundation
@testable import wristband

private actor FetchCounter {
    private(set) var count = 0
    func hit() { count += 1 }
}

private let loaderPath = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa/bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb_1.jpg"

@MainActor
private final class ViewerBox { var id: UUID? = UUID() }

@MainActor
@Suite("WristbandPhotoLoader")
struct WristbandPhotoLoaderTests {

    private func make(_ counter: FetchCounter, viewer: ViewerBox) -> WristbandPhotoLoader {
        WristbandPhotoLoader(viewerID: { viewer.id }, fetch: { _ in
            await counter.hit()
            try await Task.sleep(for: .milliseconds(20))
            return Data([1, 2, 3])
        })
    }

    @Test("second call for the same viewer and path hits the cache")
    func cacheHit() async throws {
        let counter = FetchCounter()
        let loader = make(counter, viewer: ViewerBox())
        _ = try await loader.data(for: loaderPath)
        _ = try await loader.data(for: loaderPath)
        #expect(await counter.count == 1)
    }

    @Test("a different viewer misses the first viewer's entry")
    func viewerKeyed() async throws {
        let counter = FetchCounter()
        let viewer = ViewerBox()
        let loader = make(counter, viewer: viewer)
        _ = try await loader.data(for: loaderPath)
        viewer.id = UUID()
        _ = try await loader.data(for: loaderPath)
        #expect(await counter.count == 2)
    }

    @Test("concurrent calls share one fetch")
    func dedupe() async throws {
        let counter = FetchCounter()
        let loader = make(counter, viewer: ViewerBox())
        async let first = loader.data(for: loaderPath)
        async let second = loader.data(for: loaderPath)
        _ = try await (first, second)
        #expect(await counter.count == 1)
    }

    @Test("an invalid path throws without fetching; no viewer throws")
    func rejects() async {
        let counter = FetchCounter()
        let viewer = ViewerBox()
        let loader = make(counter, viewer: viewer)
        await #expect(throws: WristbandPhotoError.invalidPath) { try await loader.data(for: "../x.png") }
        viewer.id = nil
        await #expect(throws: WristbandPhotoError.notConfigured) { try await loader.data(for: loaderPath) }
        #expect(await counter.count == 0)
    }
}
