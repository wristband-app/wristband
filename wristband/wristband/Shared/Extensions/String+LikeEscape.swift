//
//  String+LikeEscape.swift
//  wristband
//
//  Escapes LIKE wildcards so user text is matched literally by `ilike`.
//

import Foundation

extension String {
    /// Backslash first, so the escapes added for `%` and `_` are not escaped again.
    var escapedForLike: String {
        replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "%", with: "\\%")
            .replacingOccurrences(of: "_", with: "\\_")
    }
}
