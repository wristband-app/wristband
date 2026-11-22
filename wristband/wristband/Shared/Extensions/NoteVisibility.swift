//
//  NoteVisibility.swift
//  wristband
//
//  A note containing a blocked term is saved but flagged `note_hidden` by the database. Everyone
//  except the owner sees it as no note.
//

enum NoteVisibility {
    /// The note as another person should see it: nil when the server flagged it.
    static func shown(_ note: String?, hidden: Bool) -> String? {
        hidden ? nil : note
    }
}
