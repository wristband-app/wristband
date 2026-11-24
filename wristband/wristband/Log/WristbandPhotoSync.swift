//
//  WristbandPhotoSync.swift
//  wristband
//
//  DF-2c: applies a Log sheet's photo changes after the wristband row is written. Removals first
//  (rows, then objects), then adds into the free positions (upload, then row). Never throws.
//

import Foundation
import OSLog

private let logger = Logger(subsystem: "com.wristband.wristband", category: "WristbandPhotoSync")

struct WristbandPhotoSync: Sendable {

    let storage: any WristbandPhotoStoring
    let rows: any WristbandPhotoRows
    let rowWriter: any WristbandPhotoRowWriting

    static var live: WristbandPhotoSync {
        let client = SupabaseClientProvider.shared
        return WristbandPhotoSync(
            storage: SupabaseWristbandPhotoStore(client: client),
            rows: SupabaseWristbandPhotoRows(client: client),
            rowWriter: SupabaseWristbandPhotoRows(client: client)
        )
    }

    private static let positions = 0...3

    func apply(_ changes: LogPhotoChanges, wristbandID: UUID, ownerID: UUID) async -> PhotoSyncResult {
        var result = PhotoSyncResult()

        if !changes.removed.isEmpty {
            do {
                try await rowWriter.delete(photoIDs: changes.removed.map(\.id))
                // A leftover object is owner-readable only and swept on wristband or account delete.
                try? await storage.remove(paths: changes.removed.map(\.path))
            } catch {
                logger.error("photo row delete failed: \(error)")
                result.failedRemovals = changes.removed.count
            }
        }

        guard !changes.added.isEmpty else { return result }

        let taken: Set<Int>
        do {
            taken = Set(try await rows.photos(wristbandID: wristbandID).map(\.position))
        } catch {
            logger.error("photo rows re-read failed: \(error)")
            result.failedAdds = changes.added.count
            return result
        }

        let free = Self.positions.filter { !taken.contains($0) }
        result.failedAdds = max(0, changes.added.count - free.count)

        for (jpeg, position) in zip(changes.added, free) {
            let path: String
            do {
                path = try await storage.upload(jpeg, ownerID: ownerID, wristbandID: wristbandID, index: position)
            } catch {
                logger.error("photo upload failed: \(error)")
                result.failedAdds += 1
                continue
            }
            do {
                try await rowWriter.insert(wristbandID: wristbandID, ownerID: ownerID, path: path, position: position)
            } catch {
                logger.error("photo row insert failed: \(error)")
                result.failedAdds += 1
                try? await storage.remove(paths: [path])
            }
        }
        return result
    }
}
