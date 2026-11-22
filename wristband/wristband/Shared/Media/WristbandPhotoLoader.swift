//
//  WristbandPhotoLoader.swift
//  wristband
//
//  DF-2b: authenticated photo downloads with an in-memory cache. Object paths are immutable
//  (each upload gets a new name), so the path is a safe cache key; the viewer id is part of the
//  key so a second account on the device never hits the first account's entries. No disk cache.
//  Never logs paths' contents or response data.
//

import Foundation
import Supabase

protocol WristbandPhotoLoading: Sendable {
    @MainActor func data(for path: String) async throws -> Data
}

@MainActor
final class WristbandPhotoLoader: WristbandPhotoLoading {

    static let shared = WristbandPhotoLoader()

    private let viewerID: @MainActor () -> UUID?
    private let fetch: @Sendable (String) async throws -> Data
    private let cache = NSCache<NSString, NSData>()
    private var inFlight: [String: Task<Data, Error>] = [:]

    init(
        viewerID: @escaping @MainActor () -> UUID? = { SupabaseClientProvider.shared?.auth.currentUser?.id },
        fetch: @escaping @Sendable (String) async throws -> Data = { path in
            try await SupabaseWristbandPhotoStore(client: SupabaseClientProvider.shared).download(path: path)
        }
    ) {
        self.viewerID = viewerID
        self.fetch = fetch
        cache.totalCostLimit = 40 * 1024 * 1024
    }

    func data(for path: String) async throws -> Data {
        guard WristbandPhotoPaths.isValid(path) else { throw WristbandPhotoError.invalidPath }
        guard let viewer = viewerID() else { throw WristbandPhotoError.notConfigured }
        let key = "\(viewer.uuidString.lowercased())/\(path)"
        if let cached = cache.object(forKey: key as NSString) { return cached as Data }
        if let task = inFlight[key] { return try await task.value }

        let fetch = fetch
        let task = Task { try await fetch(path) }
        inFlight[key] = task
        defer { inFlight[key] = nil }
        let data = try await task.value
        cache.setObject(data as NSData, forKey: key as NSString, cost: data.count)
        return data
    }
}

#if DEBUG
import UIKit

/// Preview stub: every path loads the sample image; `.loading` never finishes.
struct PreviewPhotoLoader: WristbandPhotoLoading {
    enum Mode { case loaded, loading, failing }
    var mode: Mode = .loaded

    @MainActor func data(for path: String) async throws -> Data {
        switch mode {
        case .loaded: return PreviewImage.sample.jpegData(compressionQuality: 0.8) ?? Data()
        case .loading: try await Task.sleep(for: .seconds(3600)); return Data()
        case .failing: throw WristbandPhotoError.notConfigured
        }
    }
}
#endif
