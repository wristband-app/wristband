//
//  LineupViewModel.swift
//  wristband
//
//  State for the Lineup screen (F6-01). Data, refresh, edits and remove-with-Undo come from
//  a composed ProfileViewModel; this adds the scope and the stored ranked rows.
//  `rows` is stored (not computed in `body`); the view calls `recompute()` when
//  `source.wristbands` changes without going through here (Undo, failed delete, delayed commit).
//

import Foundation
import Observation

@MainActor
@Observable
final class LineupViewModel {

    let source: ProfileViewModel
    var scope: LineupScope = .allTime {
        didSet { recompute() }
    }
    var query = "" { didSet { updateVisibleRows() } }
    var sort: LineupSort = .ranked { didSet { updateVisibleRows() } }
    private var ranked: [LineupRow] = []
    private var searchTerm: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    var hasNoMatches: Bool { !ranked.isEmpty && rows.isEmpty }
    private(set) var rows: [LineupRow] = []
    private(set) var summary: String?

    private let now: () -> Date
    private let calendar: Calendar

    init(source: ProfileViewModel? = nil, now: @escaping () -> Date = Date.init, calendar: Calendar = .current) {
        self.source = source ?? ProfileViewModel(
            calendar: calendar,
            refreshFailureMessage: "We couldn't refresh your shows."
        )
        self.now = now
        self.calendar = calendar
    }

    var state: ProfileViewModel.LoadState { source.state }
    var hasNoWristbands: Bool { source.isEmpty }
    var isEmptyForScope: Bool { source.state == .loaded && !source.wristbands.isEmpty && ranked.isEmpty }

    func load() async {
        await source.load()
        recompute()
    }

    func refresh() async {
        await source.refresh()
        recompute()
    }

    func retry() async {
        await source.retry()
        recompute()
    }

    func applyEdit(_ edited: ProfileWristband) {
        source.applyEdit(edited)
        recompute()
    }

    func remove(_ id: UUID) {
        source.remove(id)
        recompute()
    }

    func recompute() {
        ranked = Lineup.rows(source.wristbands, scope: scope, now: now(), calendar: calendar)
        summary = Lineup.summary(ranked)
        updateVisibleRows()
    }

    private func updateVisibleRows() {
        rows = Lineup.visibleRows(ranked, query: searchTerm, sort: sort)
    }

    func spokenLabel(_ row: LineupRow) -> String {
        Lineup.spokenLabel(row, calendar: calendar)
    }

    func year(of row: LineupRow) -> Int {
        Lineup.year(of: row, calendar: calendar)
    }
}
