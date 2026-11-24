//
//  LogPhotoChanges.swift
//  wristband
//
//  DF-2c: the photo edits a Log sheet hands to its presenter, the outcome of applying them, and
//  the user-facing copy for photos that did not make it. Photos are never queued offline.
//

import Foundation

/// Photo edits from one Log sheet session. `added` holds already-processed JPEGs.
struct LogPhotoChanges: Sendable, Equatable {
    var added: [Data] = []
    var removed: [WristbandPhoto] = []

    static let none = LogPhotoChanges()

    var isEmpty: Bool { added.isEmpty && removed.isEmpty }
}

/// How many photo steps failed after the wristband itself was written.
struct PhotoSyncResult: Equatable {
    var failedAdds = 0
    var failedRemovals = 0
}

enum LogPhotoNotice {

    /// The write went to the offline queue; photo changes are not queued.
    static func queued(_ changes: LogPhotoChanges) -> String? {
        if !changes.added.isEmpty { return "Your photos didn't attach. Add them again once you're back online." }
        if !changes.removed.isEmpty { return "Your photo changes didn't save. Try again once you're back online." }
        return nil
    }

    /// The write posted; some photo steps may have failed.
    static func posted(_ result: PhotoSyncResult) -> String? {
        if result.failedAdds == 1 { return "1 photo didn't attach. Add it again from the show." }
        if result.failedAdds > 1 { return "\(result.failedAdds) photos didn't attach. Add them again from the show." }
        if result.failedRemovals > 0 { return "A photo you removed is still attached. Try removing it again." }
        return nil
    }
}
