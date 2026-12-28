//
//  WristbandPhotoLoader.swift
//  wristband
//
//  DF-2b: authenticated photo downloads, cached in memory and on disk. Object paths are immutable
//  (each upload gets a new name), so the path is a safe cache key; the viewer id is part of the
//  key so a second account on the device never hits the first account's entries. Files live in
//  Caches (iOS may clear it), are dropped after two weeks, and are all removed at sign-out.
//  Never logs paths' contents or response data.
//

import Foundation
import Supabase

protocol WristbandPhotoLoading: Sendable {
    @MainActor func data(for path: String) async throws -> Data
}

@MainActor
final class WristbandPhotoLoader: WristbandPhotoLoading {

    static let shared = WristbandPhotoLoader(
        directory: URL.cachesDirectory.appending(path: "wristband-photos", directoryHint: .isDirectory)
    )

    private let viewerID: @MainActor () -> UUID?
    private let fetch: @Sendable (String) async throws -> Data
    private let cache = NSCache<NSString, NSData>()
    private var inFlight: [String: Task<Data, Error>] = [:]
    /// Nil keeps photos in memory only.
    private let directory: URL?
    private static let maxFileAge: TimeInterval = 14 * 86_400

    init(
        viewerID: @escaping @MainActor () -> UUID? = { SupabaseClientProvider.shared?.auth.currentUser?.id },
        fetch: @escaping @Sendable (String) async throws -> Data = { path in
            try await SupabaseWristbandPhotoStore(client: SupabaseClientProvider.shared).download(path: path)
        },
        directory: URL? = nil
    ) {
        self.viewerID = viewerID
        self.fetch = fetch
        cache.totalCostLimit = 40 * 1024 * 1024
        self.directory = directory
        if let directory {
            Task.detached(priority: .background) { Self.removeFiles(in: directory, olderThan: Date(timeIntervalSinceNow: -Self.maxFileAge)) }
        }
    }

    /// Forgets every photo, in memory and on disk.
    func clear() {
        cache.removeAllObjects()
        guard let directory else { return }
        try? FileManager.default.removeItem(at: directory)
    }

    nonisolated static func removeFiles(in directory: URL, olderThan limit: Date) {
        let files = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: [.creationDateKey, .isRegularFileKey])
        while let file = files?.nextObject() as? URL {
            let values = try? file.resourceValues(forKeys: [.creationDateKey, .isRegularFileKey])
            guard values?.isRegularFile == true, let created = values?.creationDate, created < limit else { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }

    func data(for path: String) async throws -> Data {
        guard WristbandPhotoPaths.isValid(path) else { throw WristbandPhotoError.invalidPath }
        guard let viewer = viewerID() else { throw WristbandPhotoError.notConfigured }
        let key = "\(viewer.uuidString.lowercased())/\(path)"
        if let cached = cache.object(forKey: key as NSString) { return cached as Data }
        if let task = inFlight[key] { return try await task.value }

        let fetch = fetch
        let file = directory?.appending(path: key)
        let task = Task {
            if let file, let saved = await Task.detached(operation: { try? Data(contentsOf: file) }).value { return saved }
            let data = try await fetch(path)
            // The account may have signed out, and cleared the cache, while this was loading.
            if let file, viewerID() == viewer {
                await Task.detached {
                    try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try? data.write(to: file, options: .atomic)
                }.value
            }
            return data
        }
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
