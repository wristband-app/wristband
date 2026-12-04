//
//  SearchViewModel.swift
//  wristband
//
//  The F-SEARCH mode machine behind the Explore search bar (design/v7/search/SEARCH_SPEC.md §1). The
//  transition table is a pure function, so it is tested pair by pair. The view model owns the query and the
//  field's focus, and exposes the flags the view needs: Cancel, the wash over the map, the hidden filter row
//  and the hidden tab bar. Slice 2 has no cards; they arrive with the suggest and typeahead slices.
//

import Foundation
import Observation

enum SearchMode: Hashable, Sendable {
    case idle, suggest, typing
    case results(artistID: UUID)
}

enum SearchEvent: Hashable, Sendable {
    case focused(queryIsEmpty: Bool)
    case unfocused
    /// `isEmpty` is true when the trimmed query is empty.
    case queryChanged(isEmpty: Bool)
    case artistPicked(UUID)
    case cancelled
}

extension SearchMode {

    /// The §1 table. Pairs the spec leaves open follow the slice 2 plan: unfocusing suggest goes idle, unfocusing
    /// typing or results keeps the mode, and text changes in idle are ignored.
    func next(on event: SearchEvent) -> SearchMode {
        switch (self, event) {
        case (_, .cancelled): .idle
        case (_, .artistPicked(let id)): .results(artistID: id)
        case (.idle, .focused(let queryIsEmpty)): queryIsEmpty ? .suggest : .typing
        case (.idle, _): .idle
        case (.suggest, .unfocused): .idle
        case (.suggest, .focused): .suggest
        case (.typing, .focused), (.typing, .unfocused): .typing
        case (.results, .focused): .typing
        case (.results, .unfocused): self
        case (.suggest, .queryChanged(let isEmpty)), (.typing, .queryChanged(let isEmpty)), (.results, .queryChanged(let isEmpty)):
            isEmpty ? .suggest : .typing
        }
    }
}

@MainActor @Observable
final class SearchViewModel {

    private(set) var mode: SearchMode = .idle

    var query = "" {
        didSet {
            guard oldValue != query else { return }
            send(.queryChanged(isEmpty: queryIsEmpty))
        }
    }

    /// Mirrors the view's `@FocusState` both ways: the view writes it on focus changes, and `cancel()` and
    /// `pickArtist(_:)` write it to drop the keyboard.
    var isFieldFocused = false {
        didSet {
            guard oldValue != isFieldFocused else { return }
            send(isFieldFocused ? .focused(queryIsEmpty: queryIsEmpty) : .unfocused)
        }
    }

    var showsCancel: Bool { mode != .idle }
    /// Hidden in every mode but idle. The row keeps its space, so the top band never changes height.
    var hidesFilterRow: Bool { mode != .idle }
    var showsWash: Bool { isFieldFocused }
    var hidesTabBar: Bool { isFieldFocused }

    private var queryIsEmpty: Bool { query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    func cancel() {
        send(.cancelled)
        query = ""
        isFieldFocused = false
    }

    func clear() {
        query = ""
    }

    /// The query goes first: its change event lands in suggest or typing, and results must come last.
    func pickArtist(_ artist: ArtistRef) {
        query = artist.name
        send(.artistPicked(artist.id))
        isFieldFocused = false
    }

    private func send(_ event: SearchEvent) {
        mode = mode.next(on: event)
    }
}
