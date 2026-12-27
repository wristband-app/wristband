//
//  LineupViewModel.swift
//  wristband
//
//  State for the Stack tab. Data, refresh, edits and remove-with-Undo come from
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
    private var ranked: [LineupRow] = []
    var hasNoMatches: Bool { !ranked.isEmpty && rows.isEmpty }
    private(set) var rows: [LineupRow] = []
    private(set) var summary: String?
    /// Oldest first, so the newest band is on top.
    private(set) var tower: [WristbandTower.Band] = []

    private(set) var recap: YearRecap?
    private(set) var tie: TiePair?

    private let tieWriter: any TieBreakWriting
    private let now: () -> Date
    private let calendar: Calendar

    init(source: ProfileViewModel? = nil, tieWriter: any TieBreakWriting = SupabaseTieBreakWriter.live,
         now: @escaping () -> Date = Date.init, calendar: Calendar = .current) {
        self.source = source ?? ProfileViewModel(
            calendar: calendar,
            refreshFailureMessage: "We couldn't refresh your stack."
        )
        self.tieWriter = tieWriter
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

    /// Moves the show straight away; puts it back if the server didn't take it.
    func settle(_ pair: TiePair, winner: UUID?) async {
        let placed = TieBreaker.settled(pair, winner: winner, in: source.wristbands)
        applyEdit(placed)
        do {
            try await tieWriter.place(wristbandID: placed.id, at: placed.tieKey)
        } catch {
            applyEdit(pair.challenger)
            source.toast = WBToastContent(message: "We couldn't save that. Try again.", variant: .error)
        }
    }

    func remove(_ id: UUID) {
        source.remove(id)
        recompute()
    }

    func recompute() {
        ranked = Lineup.rows(source.wristbands, scope: scope, now: now(), calendar: calendar)
        summary = Lineup.summary(ranked)
        tower = source.wristbands.towerBands
        tie = TieBreaker.next(in: source.wristbands)
        recap = YearRecap(source.wristbands, now: now(), calendar: calendar)
        updateVisibleRows()
    }

    private func updateVisibleRows() {
        rows = Lineup.visibleRows(ranked, query: query, calendar: calendar)
    }

    func spokenLabel(_ row: LineupRow) -> String {
        Lineup.spokenLabel(row, calendar: calendar)
    }
}
