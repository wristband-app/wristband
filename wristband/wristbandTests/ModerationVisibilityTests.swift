//
//  ModerationVisibilityTests.swift
//  wristbandTests
//
//  Notes are flagged, not rejected. Covers the hide-from-others mapping, the objectionable-content
//  safety net on every wristband write path, and the display-name message.
//

import Testing
import Foundation
import SwiftData
import Supabase
import UIKit
@testable import wristband

/// Rejects any draft that has a note, like the old server filter; records every draft it sees.
private final class RejectingNotesWriter: OwnerScopedWristbandWriter, @unchecked Sendable {
    private(set) var drafts: [LogDraft] = []
    var rejection: Error = PostgrestError(code: "23514", message: "objectionable_content")

    func save(_ draft: LogDraft, for ownerID: UUID) async throws {
        try await save(draft)
    }

    func save(_ draft: LogDraft) async throws {
        drafts.append(draft)
        if !draft.note.isEmpty { throw rejection }
    }
}

private struct RejectingNameProfiles: AvatarStoring, ProfileWriting {
    func upload(_ jpeg: Data, for userID: UUID) async throws -> String { "x.jpg" }
    func removeAll(for userID: UUID, keeping: String?) async throws {}
    func update(userID: UUID, displayName: String?, avatarPath: String?) async throws {
        throw PostgrestError(code: "23514", message: "objectionable_content")
    }
}

@MainActor
@Suite("Moderation visibility")
struct ModerationVisibilityTests {

    private let userID = UUID()
    private let eventID = UUID()
    private var draft: LogDraft { LogDraft(eventID: eventID, score: 8, note: "rude note", visibility: .friends) }

    @Test("a flagged note is hidden from other people; a clean or missing note is unchanged")
    func hidingMapping() {
        #expect(NoteVisibility.shown("rude", hidden: true) == nil)
        #expect(NoteVisibility.shown("nice", hidden: false) == "nice")
        #expect(NoteVisibility.shown(nil, hidden: false) == nil)
    }

    @Test("only the content filter's 23514 counts as objectionable")
    func classification() {
        #expect(isObjectionableContentError(PostgrestError(code: "23514", message: "objectionable_content")))
        #expect(!isObjectionableContentError(PostgrestError(code: "23514", message: "other check")))
        #expect(!isObjectionableContentError(PostgrestError(code: "42501", message: "objectionable_content")))
    }

    @Test("a rejected note is retried without the note and the wristband is kept")
    func retryWithoutNote() async throws {
        let writer = RejectingNotesWriter()
        try await writer.saveKeepingWristband(draft)
        #expect(writer.drafts.map(\.note) == ["rude note", ""])
        #expect(writer.drafts.last?.score == 8)
    }

    @Test("the offline queue keeps the wristband when the note is rejected")
    func queueKeepsWristband() async throws {
        let container = try ModelContainer(
            for: PendingWristbandWrite.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let writer = RejectingNotesWriter()
        let id = userID
        let store = PendingWristbandWritesStore(
            container: container, writer: writer, currentUserIDProvider: { id }, monitorsNetwork: false)
        try store.enqueue(draft, for: userID)

        await store.flush()

        #expect(writer.drafts.map(\.note) == ["rude note", ""])
        // Saved without the note, so the row left the queue because it succeeded, not because it was dropped.
        #expect(try container.mainContext.fetchCount(FetchDescriptor<PendingWristbandWrite>()) == 0)
    }

    @Test("a display name the server rejects shows the name message")
    func displayNameMessage() async {
        let backend = RejectingNameProfiles()
        let viewModel = PhotoStepViewModel(avatars: backend, profiles: backend, userID: userID, processor: { $0 })
        viewModel.name = "Something rude"
        #expect(await viewModel.save() == false)
        #expect(viewModel.saveError == "That name isn't allowed.")
    }
}
