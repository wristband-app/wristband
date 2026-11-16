//
//  UsernameValidation.swift
//  wristband
//
//  Pure, non-isolated validation helpers for the username picker (F1-04).
//  No SwiftUI import; every function is trivially unit-testable in isolation.
//
//  Mirrors the DB check constraint `profiles_username_format`:
//    ^[a-z0-9_.]{3,20}$
//
//  Validation precedence (matches V4Username.dc.html renderVals(), lines 44–47):
//    1. count < 3  → .helperTooShort  (secondary colour, no error outline)
//    2. count > 20 → .errorTooLong    (danger colour, error outline)
//    3. bad chars  → .errorFormat     (danger colour, error outline)
//    4. format OK  → nil (fall through to availability debounce)
//

import Foundation

// MARK: - Normalise

/// Lowercases `input` and strips any character not in `[a-z0-9_.]`.
///
/// Called on every keystroke so pasting "Jordan A. " becomes "jordana."
/// without any perceptible flicker. The trailing dot is preserved; the
/// DB check constraint permits dots anywhere inside the 3–20 range.
func normalise(_ input: String) -> String {
    input.lowercased().filter { "abcdefghijklmnopqrstuvwxyz0123456789_.".contains($0) }
}

// MARK: - Synchronous validation

/// Runs length and character-set checks against a normalised username.
///
/// Returns the appropriate `UsernameViewState` error when the string
/// fails a rule, or `nil` when the format is valid and an availability
/// check should be scheduled.
///
/// - Parameter name: A normalised string (output of `normalise(_:)`).
func syncValidate(_ name: String) -> UsernameViewState? {
    if name.count < 3  { return .helperTooShort }
    if name.count > 20 { return .errorTooLong }
    // Allowed-character check: lowercase letters, digits, dots, underscores.
    if name.range(of: "^[a-z0-9_.]+$", options: .regularExpression) == nil {
        return .errorFormat
    }
    return nil
}

// MARK: - Suggestion generation

/// Generates up to three username suggestions from a taken seed name.
///
/// Candidates: `{name}27`, `{name}_live`, `{name}.1`.
/// Each is filtered by the full regex `^[a-z0-9_.]{3,20}$`
/// so suggestions that overflow 20 characters (or are otherwise invalid)
/// are silently dropped. The caller probes remaining candidates for
/// availability before displaying them.
///
/// - Parameter name: The taken username seed (must already be valid format).
/// - Returns: Ordered list of valid-format candidates (0–3 items).
func generateSuggestions(from name: String) -> [String] {
    [name + "27", name + "_live", name + ".1"].filter { candidate in
        candidate.range(of: "^[a-z0-9_.]{3,20}$", options: .regularExpression) != nil
    }
}
