//
//  SearchTypeaheadCard.swift
//  wristband
//
//  What the search field shows once there are two characters (design/v7/search/V7SearchType.dc.html): the
//  All / Artists / Shows / Venues picker, up to five rows from `search_suggest` with the match in ExtraBold,
//  and a "Search “q”" row. After that row (or Return) it lists up to twenty. First-load, empty and error
//  states live here too.
//

import SwiftUI

struct SearchTypeaheadCard: View {

    @Bindable var search: SearchViewModel
    let maxHeight: CGFloat
    let onPick: (SearchHit) -> Void

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.wbReduceMotion) private var reduceMotionOverride
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    // V7SearchType search row: min-height 52.
    private static let searchRowHeight: CGFloat = 52

    private var reduceMotion: Bool { systemReduceMotion || reduceMotionOverride }

    var body: some View {
        SearchCard(maxHeight: maxHeight) {
            VStack(spacing: 0) {
                scopeControl
                    .padding(.horizontal, Spacing.sm)
                    .padding(.top, Spacing.sm)
                    .padding(.bottom, Spacing.xxs)
                    .sensoryFeedback(Haptics.selection(), trigger: search.scope)
                rows
                    .padding(.horizontal, Spacing.md)
                    .padding(.bottom, Spacing.xxs)
            }
        }
        .accessibilityLabel("Search matches")
        .onChange(of: search.hitsAnnouncementTrigger) {
            let count = search.visibleHits.count
            AccessibilityNotification.Announcement(count == 0 ? "No matches" : count == 1 ? "1 match" : "\(count) matches").post()
        }
    }

    /// The four-segment control stacks into four tall rows at accessibility sizes and leaves room for about one
    /// hit, so there it is one line: a menu that reads "Search in: Artists".
    @ViewBuilder
    private var scopeControl: some View {
        let animation = Motion.resolved(Motion.standard, reduceMotion: reduceMotion)
        if dynamicTypeSize.isAccessibilitySize {
            Menu {
                Picker("Search in", selection: $search.scope.animation(animation)) {
                    ForEach(SearchScope.allCases) { Text($0.title).tag($0) }
                }
            } label: {
                SearchScopeMenuLabel(title: search.scope.title)
            }
            .accessibilityLabel("Search in")
            .accessibilityValue(search.scope.title)
        } else {
            WBSegmentedControl(
                selection: $search.scope.animation(animation),
                options: SearchScope.allCases, title: \.title, accessibilityLabel: "Search in"
            )
        }
    }

    @ViewBuilder
    private var rows: some View {
        let text = search.trimmedText
        VStack(spacing: 0) {
            if search.typeaheadState == .failed {
                message("Couldn't search right now") {
                    Button("Try again") { search.retryTypeahead() }
                        .wbType(.controlLabel)
                        .foregroundStyle(Color.wbOrangeText)
                        .frame(minHeight: Spacing.touchTarget)
                }
            } else if search.showsNoMatches {
                message("No matches for “\(text)”") {
                    Text("Try another spelling or another tab.").wbType(.caption).foregroundStyle(Color.wbSecondary)
                }
            } else {
                if search.isFirstLoad {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: SearchHitRow.minHeight)
                        .accessibilityLabel("Searching")
                }
                let hits = search.visibleHits
                ForEach(hits) { hit in
                    // The last row has no line under it unless the search row follows.
                    SearchHitRow(hit: hit, query: text, showsSeparator: hit.id != hits.last?.id || search.showsSearchRow, onPick: onPick)
                }
                if search.showsSearchRow {
                    Button { search.submit() } label: {
                        HStack(spacing: Spacing.sm) {
                            Image(systemName: "magnifyingglass")
                                .foregroundStyle(Color.wbSecondary)
                                .frame(width: Spacing.touchTarget)
                            Text("Search “\(text)”")
                                .wbType(.introBody)
                                .foregroundStyle(Color.wbInk)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(minHeight: Self.searchRowHeight)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Search for \(text)")
                    .accessibilityHint("Shows all matches")
                    .accessibilityAddTraits(.isButton)
                }
            }
        }
    }

    private func message<Detail: View>(_ title: String, @ViewBuilder detail: () -> Detail) -> some View {
        VStack(spacing: Spacing.xxs) {
            Text(title).wbType(.headline).foregroundStyle(Color.wbInk)
            detail()
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.xl)
        .accessibilityElement(children: .contain)
    }
}

/// The compact scope menu's label: fill pill, one line of text that wraps rather than truncates, 44 pt tall.
struct SearchScopeMenuLabel: View {

    let title: String

    var body: some View {
        HStack(spacing: Spacing.xs) {
            Text("Search in: \(title)")
            Image(systemName: "chevron.down").accessibilityHidden(true)
        }
        .wbType(.pillLabel)
        .foregroundStyle(Color.wbInk)
        .padding(.horizontal, Spacing.sm)
        .frame(maxWidth: .infinity, minHeight: Spacing.touchTarget, alignment: .leading)
        .background(Color.wbFill, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
        .contentShape(Rectangle())
    }
}

#if DEBUG
/// Settles the typeahead before the card is shown, so a preview renders the answered state.
private struct TypeaheadCardPreviewHost: View {
    let search: SearchViewModel

    var body: some View {
        SearchTypeaheadCard(search: search, maxHeight: SearchCardLayout.cap, onPick: { _ in })
            .padding(.horizontal, SearchCardLayout.sideInset)
            .padding(.top, Spacing.xl)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(Color.wbFill)
    }
}

#Preview("Typeahead card · “dan” All") {
    TypeaheadCardPreviewHost(search: SearchFixtures.previewSearch(focused: true, query: "dan"))
}

#Preview("Typeahead card · Artists") {
    TypeaheadCardPreviewHost(search: SearchFixtures.previewSearch(focused: true, query: "dan", scope: .artists))
}

#Preview("Typeahead card · full search") {
    TypeaheadCardPreviewHost(search: SearchFixtures.previewSearch(focused: true, query: "dan", scope: .shows, expanded: true))
}

#Preview("Typeahead card · no matches") {
    TypeaheadCardPreviewHost(search: SearchFixtures.previewSearch(focused: true, query: "zzz"))
}

#Preview("Typeahead card · error") {
    TypeaheadCardPreviewHost(search: SearchFixtures.previewSearch(focused: true, query: "dan", repository: FailingSearchRepository()))
}

#Preview("Typeahead card · first load") {
    TypeaheadCardPreviewHost(search: SearchFixtures.previewSearch(focused: true, query: "dan", repository: HangingSearchRepository()))
}

#Preview("Typeahead card · AX3") {
    TypeaheadCardPreviewHost(search: SearchFixtures.previewSearch(focused: true, query: "dan"))
        .environment(\.dynamicTypeSize, .accessibility3)
}
#endif

#if DEBUG
#Preview("Typeahead card · AX5 compact scope") {
    TypeaheadCardPreviewHost(search: SearchFixtures.previewSearch(focused: true, query: "dan", scope: .artists))
        .environment(\.dynamicTypeSize, .accessibility5)
}
#endif
