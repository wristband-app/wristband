//
//  WristbandDetailSections.swift
//  wristband
//
//  The pieces of the Wristband detail screen (F5-02). Design: design/v4/screens/V4Ticket.dc.html.
//  Each piece takes plain values and closures; the screen owns state.
//

import SwiftUI

// MARK: - Stat band

/// Rank, everyone's average, friends there. Same look as `ProfileStatBand`.
struct DetailStatBand: View {
    let rank: WristbandRank?
    let scoreState: SectionState<EventScore>
    let friendsState: SectionState<[FriendWristbandEntry]>
    let onOpenEvent: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isLoadingAverage: Bool { if case .loading = scoreState { true } else { false } }
    private var isLoadingFriends: Bool { if case .loading = friendsState { true } else { false } }

    var body: some View {
        let average = DetailStatText.average(scoreState)
        let friends = DetailStatText.friends(friendsState)
        let rankCell = rank.map { (value: $0.valueText, caption: $0.captionText, spoken: $0.spoken) }
            ?? (value: "—", caption: "all time", spoken: "Rank not available")
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 0) {
                    cell(rankCell, isLoading: false, opensEvent: false, showsDivider: false).padding(.vertical, Spacing.xs)
                    hairline
                    cell(average, isLoading: isLoadingAverage, opensEvent: true, showsDivider: false).padding(.vertical, Spacing.xs)
                    hairline
                    cell(friends, isLoading: isLoadingFriends, opensEvent: true, showsDivider: false).padding(.vertical, Spacing.xs)
                }
            } else {
                HStack(alignment: .top, spacing: 0) {
                    cell(rankCell, isLoading: false, opensEvent: false, showsDivider: false)
                    cell(average, isLoading: isLoadingAverage, opensEvent: true, showsDivider: true)
                    cell(friends, isLoading: isLoadingFriends, opensEvent: true, showsDivider: true)
                }
            }
        }
        .padding(.vertical, 14) // V4Ticket: padding 14px 0
        .overlay(alignment: .top) { hairline }
        .overlay(alignment: .bottom) { hairline }
    }

    private var hairline: some View {
        Rectangle().fill(Color.wbHairline).frame(height: 1)
    }

    @ViewBuilder
    private func cell(_ content: DetailStatText.Cell, isLoading: Bool, opensEvent: Bool, showsDivider: Bool) -> some View {
        let body = VStack(alignment: .leading, spacing: 0) {
            Text(content.value)
                .wbType(.statValue)
                .foregroundStyle(Color.wbInk)
                .redacted(reason: isLoading ? .placeholder : [])
            Text(content.caption)
                .wbType(.statLabel)
                .foregroundStyle(Color.wbSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, showsDivider ? 14 : 0) // V4Ticket: cells 2-3 padding-left 14px
        .overlay(alignment: .leading) {
            if showsDivider { Rectangle().fill(Color.wbHairline).frame(width: 1) }
        }
        .contentShape(Rectangle())
        if opensEvent {
            Button(action: onOpenEvent) { body }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(content.spoken)
                .accessibilityHint("Opens the event")
        } else {
            body
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(content.spoken)
        }
    }
}

// MARK: - Overline

private struct DetailOverline: View {
    let title: String

    var body: some View {
        Text(title)
            .wbType(.overline)
            .textCase(.uppercase)
            .foregroundStyle(Color.wbSecondary)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Note

struct DetailNoteSection: View {
    let note: String?

    private var text: String? {
        guard let note, !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return note
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) { // V4Ticket: note margin-top 8px
            DetailOverline(title: "Your note")
            Text(text ?? "No note yet.")
                .wbType(.noteBody)
                .foregroundStyle(text == nil ? Color.wbSecondary : Color.wbInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Photos

/// Loading, empty, grid and unavailable. V4Ticket: 3 equal columns, gap 8, radius 12, square.
struct DetailPhotosSection: View {
    let state: SectionState<[WristbandPhoto]>
    var loader: any WristbandPhotoLoading = WristbandPhotoLoader.shared

    private let columns = Array(repeating: GridItem(.flexible(), spacing: Spacing.xs), count: 3)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { // V4Ticket: grid margin-top 10px
            DetailOverline(title: "Photos")
            switch state {
            case .loading:
                LazyVGrid(columns: columns, spacing: Spacing.xs) {
                    ForEach(0..<3, id: \.self) { _ in
                        Color.wbFill
                            .aspectRatio(1, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: Radius.field, style: .continuous))
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Loading photos")
            case .loaded(let photos) where photos.isEmpty:
                message("No photos yet.")
            case .loaded(let photos):
                LazyVGrid(columns: columns, spacing: Spacing.xs) {
                    ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                        WristbandPhotoTile(path: photo.path, loader: loader)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Photo \(index + 1) of \(photos.count)")
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Photos, \(photos.count)")
            case .unavailable:
                message("Photos aren't available right now.")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func message(_ text: String) -> some View {
        Text(text).wbType(.body).foregroundStyle(Color.wbSecondary)
    }
}

// MARK: - With

/// Friends who logged the same show. Renders nothing until there is something to show.
struct DetailWithSection: View {
    let friendsState: SectionState<[FriendWristbandEntry]>

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if case .loaded(let friends) = friendsState, !friends.isEmpty,
           let names = WithNames.text(friends.map(\.displayName)) {
            VStack(alignment: .leading, spacing: 10) { // V4Ticket: row margin-top 10px
                DetailOverline(title: "With")
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
                    : AnyLayout(HStackLayout(spacing: 10)) // V4Ticket: gap 10px
                layout {
                    HStack(spacing: 10) {
                        ForEach(friends.prefix(3)) { friend in
                            AvatarView(
                                url: friend.avatarURL, initial: WithNames.initials(friend.displayName),
                                seed: friend.ownerID, diameter: 40, type: .profileCount
                            )
                        }
                    }
                    Text(names)
                        .wbType(.detailNames)
                        .foregroundStyle(Color.wbInkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("With \(names)")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Event link

struct DetailEventLinkRow: View {
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack {
                Text("See the event")
                    .wbType(.linkRow)
                    .foregroundStyle(Color.wbInk)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.wbCaption.weight(.bold))
                    .foregroundStyle(Color.wbDashedStroke) // V4Ticket #B8B8C2, same hex as this token
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 52) // V4Ticket line 41: min-height 52px
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .top) { Rectangle().fill(Color.wbHairline).frame(height: 1) }
        .overlay(alignment: .bottom) { Rectangle().fill(Color.wbHairline).frame(height: 1) }
        .accessibilityHint("Opens the event page")
    }
}

// MARK: - Action buttons

/// Edit (1/3) and Share (2/3). Share opens ShareView. Stacked, primary first, at accessibility sizes.
struct DetailActionButtons: View {
    let isSaving: Bool
    let onEdit: () -> Void
    let onShare: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var barWidth: CGFloat = 0

    private let gap: CGFloat = 10 // V4Ticket: gap 10px

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: Spacing.xs) {
                shareButton
                editButton
            }
        } else {
            HStack(spacing: gap) {
                editButton.frame(width: max(0, (barWidth - gap) / 3))
                shareButton
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { barWidth = $0 }
        }
    }

    private var editButton: some View {
        Button("Edit", action: onEdit)
            .buttonStyle(.wbFill)
            .disabled(isSaving)
            .accessibilityHint("Opens the log sheet with your rating and note")
    }

    private var shareButton: some View {
        Button(action: onShare) { Label("Share", systemImage: "square.and.arrow.up") }
            .buttonStyle(.wbInk)
            .accessibilityHint("Opens share options for this wristband")
    }
}

// MARK: - Previews

#if DEBUG
private let previewFriends: [FriendWristbandEntry] = ["Maya Chen", "Dev Patel", "Sam Okafor", "Lee Wong"].enumerated().map {
    FriendWristbandEntry(
        ownerID: UUID(uuidString: "0000000A-0000-0000-0000-00000000000\($0.offset)")!,
        displayName: $0.element, username: "u\($0.offset)", avatarURL: nil, score: 8, note: nil
    )
}

private let previewScore = EventScore(avg: 8.7, count: 24, buckets: Array(repeating: 1, count: 11))

private let previewPhotos = (0..<4).map {
    WristbandPhoto(
        id: UUID(), wristbandID: UUID(),
        path: "11111111-1111-1111-1111-111111111111/22222222-2222-2222-2222-222222222222_\($0).jpg", position: $0
    )
}

private struct SectionsPreview: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                DetailStatBand(rank: WristbandRank(position: 2, total: 24), scoreState: .loaded(previewScore),
                               friendsState: .loaded(previewFriends), onOpenEvent: {})
                DetailStatBand(rank: WristbandRank(position: 1, total: 1),
                               scoreState: .loaded(EventScore(avg: 7, count: 2, buckets: [])),
                               friendsState: .loaded([]), onOpenEvent: {})
                DetailStatBand(rank: nil, scoreState: .loading, friendsState: .unavailable, onOpenEvent: {})
                DetailNoteSection(note: ProfileFixtures.fixtureNote)
                DetailNoteSection(note: nil)
                DetailPhotosSection(state: .loading)
                DetailPhotosSection(state: .loaded([]))
                DetailPhotosSection(state: .loaded(Array(previewPhotos.prefix(1))), loader: PreviewPhotoLoader())
                DetailPhotosSection(state: .loaded(previewPhotos), loader: PreviewPhotoLoader())
                DetailPhotosSection(state: .unavailable)
                DetailWithSection(friendsState: .loaded(Array(previewFriends.prefix(2))))
                DetailWithSection(friendsState: .loaded(previewFriends))
                DetailEventLinkRow(onTap: {})
                DetailActionButtons(isSaving: false, onEdit: {}, onShare: {})
            }
            .padding(.horizontal, Spacing.lg)
        }
        .background(Color.wbPaper)
    }
}

#Preview("Detail sections") { SectionsPreview() }
#Preview("Detail sections · AX5") { SectionsPreview().environment(\.dynamicTypeSize, .accessibility5) }
#endif
