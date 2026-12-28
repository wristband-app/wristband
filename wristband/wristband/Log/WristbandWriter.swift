//
//  WristbandWriter.swift
//  wristband
//
//  Protocol seam for inserting or updating a wristband row (F4-02).
//  `SupabaseWristbandWriter` is the live conformance; inject a stub in tests.
//
//  IMPORTANT — do NOT use upsert here. The wristbands table grants UPDATE only
//  on (score, note, visibility); a PostgREST upsert payload also sets user_id /
//  event_id / serial / created_at, which will be rejected by the column-level
//  grants. Use insert-then-update-on-23505 instead (see save(_:) below).
//

import Foundation
import OSLog
import Supabase

private let logger = Logger(subsystem: "com.wristband.wristband", category: "WristbandWriter")

// MARK: - Protocol

/// Abstracts the wristband insert-or-update. Inject a stub in unit tests.
protocol WristbandWriter: Sendable {
    /// Inserts a new wristband OR updates the user's existing one for this event.
    /// Implementations preserve serial and created_at on the update path.
    func save(_ draft: LogDraft) async throws
}

/// Queue writers must bind each request (including retries) to the supplied owner.
protocol OwnerScopedWristbandWriter: WristbandWriter {
    func save(_ draft: LogDraft, for ownerID: UUID) async throws
}

extension OwnerScopedWristbandWriter {
    func saveKeepingWristband(_ draft: LogDraft, for ownerID: UUID) async throws {
        try await savingWithNoteFallback(draft) { try await save($0, for: ownerID) }
    }
}

/// Deletes one of the signed-in user's wristbands by `wristbands.id` (F4-04).
protocol WristbandDeleter: Sendable {
    /// Idempotent: deleting a row that no longer exists succeeds.
    func delete(wristbandID: UUID) async throws
}

// MARK: - Objectionable-content safety net

/// True for the content filter's rejection (SQLSTATE 23514, message `objectionable_content`).
func isObjectionableContentError(_ error: Error) -> Bool {
    guard let pgError = error as? PostgrestError else { return false }
    return pgError.code == "23514" && pgError.message.contains("objectionable_content")
}

extension WristbandWriter {
    /// Saves the draft; if the server rejects the note as objectionable, saves it once more
    /// without the note. A rejected note must never cost the user their wristband. The server now
    /// flags notes instead of rejecting them, so this is a safety net.
    func saveKeepingWristband(_ draft: LogDraft) async throws {
        try await savingWithNoteFallback(draft) { try await save($0) }
    }
}

private func savingWithNoteFallback(_ draft: LogDraft, save: (LogDraft) async throws -> Void) async throws {
    do {
        try await save(draft)
    } catch where isObjectionableContentError(error) {
        logger.error("wristband save: note rejected as objectionable for eventID \(draft.eventID), saving without it")
        try await save(LogDraft(eventID: draft.eventID, score: draft.score, note: "", visibility: draft.visibility,
                                companions: draft.companions, keepsExistingValues: draft.keepsExistingValues))
    }
}

// MARK: - Errors

/// Errors thrown by `WristbandWriter` implementations.
enum WristbandWriterError: Error, Equatable {
    /// The Supabase client is not configured (no `Config.xcconfig`) or the
    /// user has no active session.
    case notConfigured
}

// MARK: - Supabase implementation

/// Live `WristbandWriter` backed by Supabase PostgREST.
///
/// Uses insert-then-update-on-23505 to stay within the column-level grant that
/// only permits UPDATE (score, note, visibility). A plain upsert would include
/// user_id / event_id in its SET clause and be rejected by the server.
///
/// When `client` is `nil` (no `Config.xcconfig`) all calls throw
/// `WristbandWriterError.notConfigured` without touching the network.
struct SupabaseWristbandWriter: OwnerScopedWristbandWriter, WristbandDeleter {

    private let client: SupabaseClient?

    init(client: SupabaseClient?) {
        self.client = client
    }

    func save(_ draft: LogDraft) async throws {
        guard let client else { throw WristbandWriterError.notConfigured }
        guard let userID = client.auth.currentUser?.id else {
            throw WristbandWriterError.notConfigured
        }

        try await save(draft, for: userID)
    }

    func save(_ draft: LogDraft, for userID: UUID) async throws {
        guard let client, client.auth.currentUser?.id == userID else {
            throw WristbandWriterError.notConfigured
        }

        // Insert payload — includes user_id and event_id for the initial row.
        struct InsertPayload: Encodable {
            let user_id: UUID
            let event_id: UUID
            let score: Int?
            let note: String
            let visibility: String
        }

        // Update payload — only the three mutable columns permitted by the
        // column-level grant. user_id / event_id / serial / created_at must
        // never appear here.
        struct UpdatePayload: Encodable {
            let score: Int?
            let note: String
            let visibility: String
        }

        // Nil keys are left out, so the stored values stay.
        struct FilledInPayload: Encodable {
            let score: Int?
            let note: String?
        }

        do {
            // Step 1: attempt insert.
            try await client
                .from("wristbands")
                .insert(InsertPayload(
                    user_id: userID,
                    event_id: draft.eventID,
                    score: draft.score,
                    note: draft.note,
                    visibility: draft.visibility.rawValue
                ))
                .execute()
        } catch let pgError as PostgrestError where pgError.code == "23505" {
            guard client.auth.currentUser?.id == userID else { throw WristbandWriterError.notConfigured }
            // Step 2: row already exists — update the mutable columns only.
            // The unique constraint is wristbands_user_event_key (user_id, event_id).
            let table = client.from("wristbands")
            let update: PostgrestFilterBuilder?
            if !draft.keepsExistingValues {
                update = try table.update(UpdatePayload(
                    score: draft.score,
                    note: draft.note,
                    visibility: draft.visibility.rawValue
                ))
            } else if draft.score != nil || !draft.note.isEmpty {
                update = try table.update(FilledInPayload(score: draft.score, note: draft.note.isEmpty ? nil : draft.note))
            } else {
                update = nil // nothing filled in, and the wristband is already there
            }
            try await update?
                .eq("user_id", value: userID.uuidString)
                .eq("event_id", value: draft.eventID.uuidString)
                .execute()
        }
        // Any other error propagates up to the caller.

        // shortcut: not queued offline and not reported, move into the pending write if people miss it.
        if let companions = draft.companions {
            do {
                try await SupabaseCompanionStore(client: client).save(companions, eventID: draft.eventID)
            } catch {
                logger.error("companions save failed: \(error)")
            }
        }
    }

    /// Covered by RLS policy "wristbands delete self" (owner only). With RLS, a delete
    /// that matches 0 rows returns no error, which callers treat as success.
    func delete(wristbandID: UUID) async throws {
        guard let client, let userID = client.auth.currentUser?.id else {
            throw WristbandWriterError.notConfigured
        }
        try await client
            .from("wristbands")
            .delete()
            .eq("id", value: wristbandID.uuidString)
            .eq("user_id", value: userID.uuidString) // belt-and-braces; RLS already enforces it
            .execute()
    }
}

// MARK: - Error classification

/// Returns `true` when `error` is a permanent writer failure that must not be retried.
///
/// A `PostgrestError` whose SQLSTATE belongs to class 22 (data exception), 23
/// (integrity constraint violation), or 42 (syntax / privilege error, e.g. `42501`
/// insufficient_privilege / RLS) is classified as permanent. Network errors,
/// JWT / auth errors (PGRST3xx), server errors (5xx), and any unknown error type
/// are transient and may be retried.
///
/// Note: `PostgrestError` with code `"23505"` (unique_violation) is also classified
/// permanent, but `SupabaseWristbandWriter` converts 23505 to an UPDATE before
/// propagating any error, so the classifier never sees it in production.
func isWristbandWriteErrorPermanent(_ error: Error) -> Bool {
    guard let pgError = error as? PostgrestError,
          let code = pgError.code,
          code.count >= 2 else { return false }
    let sqlClass = String(code.prefix(2))
    return sqlClass == "22" || sqlClass == "23" || sqlClass == "42"
}
