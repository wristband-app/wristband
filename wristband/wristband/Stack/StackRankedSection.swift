//
//  StackRankedSection.swift
//  wristband
//
//  "Your best nights": filters, a podium for the top three, then numbered bands.
//  Design: design/v8/Ranked.dc.html.
//

import SwiftUI

struct StackRankedSection: View {

    @Bindable var viewModel: LineupViewModel
    let zoomNamespace: Namespace.ID
    let onOpen: (ProfileWristband) -> Void

    @State private var isSearching = false
    @State private var podiumIsUp = false
    @State private var shownTie: TiePair?
    @FocusState private var searchFocused: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride

    private var reduceMotion: Bool { systemReduceMotion || reduceMotionOverride }

    /// The podium needs three rated shows, and only makes sense on the unsearched list.
    private var podium: [LineupRow] {
        let top = Array(viewModel.rows.prefix(3))
        guard !dynamicTypeSize.isAccessibilitySize, viewModel.query.isEmpty,
              top.count == 3, top.allSatisfy({ $0.item.score != nil }) else { return [] }
        return top
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your best nights")
                        .wbType(.profileName)
                        .foregroundStyle(Color.wbInk)
                        .accessibilityAddTraits(.isHeader)
                    if let summary = viewModel.summary {
                        Text(summary).wbType(.meta).foregroundStyle(Color.wbSecondary)
                    }
                }
                Spacer(minLength: 0)
                WBCircleButton(isSearching ? "Close search" : "Search your shows",
                               systemImage: isSearching ? "xmark" : "magnifyingglass") { toggleSearch() }
            }
            if isSearching {
                SearchBar(
                    query: $viewModel.query,
                    isFocused: $searchFocused,
                    showsCancel: false,
                    onSubmit: { searchFocused = false },
                    onCancel: {},
                    onClear: { viewModel.query = "" },
                    prompt: "Search my shows",
                    searchLabel: "Search my shows by artist, show, tour, venue, city or year",
                    floats: false
                )
                .transition(.opacity)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Spacing.xs) {
                    ForEach(LineupScope.allCases) { scope in
                        WBChip(title: scope.title, isOn: viewModel.scope == scope) {
                            withAnimation(Motion.resolved(Motion.standard, reduceMotion: reduceMotion)) {
                                viewModel.scope = scope
                            }
                        }
                    }
                }
            }
            .contentMargins(.horizontal, Spacing.lg, for: .scrollContent)
            .padding(.horizontal, -Spacing.lg)
            if viewModel.isEmptyForScope {
                nothingHere(viewModel.scope == .festivals ? "No festivals yet." : "No shows this year yet.",
                            action: "Show all time") { viewModel.scope = .allTime }
            } else if viewModel.hasNoMatches {
                nothingHere("No matching shows.", action: "Clear search") { viewModel.query = "" }
            } else {
                if let tie = viewModel.tie, viewModel.query.isEmpty { tieRow(tie) }
                if !podium.isEmpty { podiumView }
                rows
            }
        }
    }

    private func tieRow(_ tie: TiePair) -> some View {
        Button { shownTie = tie } label: {
            HStack(spacing: Spacing.sm) {
                HStack(spacing: -18) {
                    ForEach([tie.challenger, tie.holder]) {
                        WristbandThumbnail(style: $0.wristband.style, size: 40, pageColor: .wbFill)
                    }
                }
                Text("Two \(tie.score)s. Which was better?")
                    .wbType(.headline)
                    .foregroundStyle(Color.wbInk)
                    .multilineTextAlignment(.leading)
                    .contentTransition(.opacity)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").foregroundStyle(Color.wbSecondary).accessibilityHidden(true)
            }
            .padding(.horizontal, Spacing.md)
            .padding(.vertical, Spacing.xs)
            .frame(minHeight: 60)
            .background(Color.wbFill, in: .rect(cornerRadius: 30, style: .continuous))
        }
        .buttonStyle(.wbPress)
        .accessibilityHint("Settles the order of \(tie.challenger.event.name) and \(tie.holder.event.name)")
        .transition(.opacity)
        .fullScreenCover(item: $shownTie) { tie in
            VersusView(pair: tie, items: viewModel.source.wristbands) { answer in
                shownTie = nil
                if case .decided(let winner) = answer { Task { await viewModel.settle(tie, winner: winner) } }
            }
        }
    }

    private func toggleSearch() {
        withAnimation(Motion.resolved(Motion.standard, reduceMotion: reduceMotion)) {
            isSearching.toggle()
            if !isSearching { viewModel.query = "" }
        }
        searchFocused = isSearching
    }

    private func nothingHere(_ message: String, action: LocalizedStringKey, perform: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(message).wbType(.headline).foregroundStyle(Color.wbInk)
            Button(action, action: perform).buttonStyle(.wbFill)
        }
        .padding(.top, Spacing.md)
    }

    // MARK: Podium

    private var podiumView: some View {
        HStack(alignment: .bottom, spacing: Spacing.xs) {
            // Second, first, third, left to right.
            ForEach([podium[1], podium[0], podium[2]]) { row in
                Button { onOpen(row.item) } label: { step(row) }
                    .buttonStyle(.wbPress)
                    .accessibilityLabel(viewModel.spokenLabel(row))
                    .accessibilityHint("Opens this wristband")
                    .accessibilitySortPriority(Double(-row.rank))
            }
        }
        .accessibilityElement(children: .contain)
        .onAppear { podiumIsUp = true }
    }

    private func step(_ row: LineupRow) -> some View {
        let style = row.item.wristband.style
        let height: CGFloat = switch row.rank { case 1: 150; case 2: 116; default: 94 }
        let isUp = podiumIsUp || reduceMotion
        // Third place rises first, the winner last.
        let delay = reduceMotion ? 0 : Double(3 - row.rank) * 0.09
        return VStack(spacing: 0) {
            WristbandThumbnail(style: style, size: 84, pageColor: .clear)
                .matchedTransitionSource(id: row.id, in: zoomNamespace)
                .zIndex(1)
                .padding(.bottom, -22)
                .offset(y: isUp ? 0 : -60)
                .opacity(podiumIsUp ? 1 : 0)
            VStack {
                Text("\(row.rank)")
                    .wbType(row.rank == 1 ? .display : .heroScore)
                Spacer(minLength: 0)
                Text(row.item.event.name)
                    .wbType(.metaStrong)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(Color.wbInk)
            .padding(.top, Spacing.xl)
            .padding([.horizontal, .bottom], Spacing.xs)
            .frame(maxWidth: .infinity)
            .frame(height: isUp ? height : 40)
            .background(style.color, in: .rect(cornerRadius: Radius.shareTile, style: .continuous))
        }
        .frame(height: 212, alignment: .bottom)
        .animation(Motion.resolved(Motion.arrival, reduceMotion: reduceMotion).delay(delay), value: podiumIsUp)
    }

    // MARK: Rows

    private var rows: some View {
        LazyVStack(spacing: Spacing.xs) {
            ForEach(viewModel.rows.dropFirst(podium.count)) { row in
                Button { onOpen(row.item) } label: { numbered(row) }
                    .buttonStyle(.wbPress)
                    .accessibilityLabel(viewModel.spokenLabel(row))
                    .accessibilityHint("Opens this wristband")
            }
        }
        .wbAnimation(Motion.standard, value: viewModel.rows)
    }

    private func numbered(_ row: LineupRow) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xxs))
            : AnyLayout(HStackLayout(spacing: Spacing.xs))
        return layout {
            Text("\(row.rank)")
                .wbType(.posterTitle)
                .foregroundStyle(Color.wbInk)
                .contentTransition(.numericText(value: Double(row.rank)))
                .frame(minWidth: 26)
            WristbandView(wristband: row.item.wristband, size: .row, variant: .yours)
                .matchedTransitionSource(id: row.id, in: zoomNamespace)
        }
    }
}
