//
//  IntroSlideArt.swift
//  wristband
//
//  F9-01: the three decorative intro illustrations (V4Intro1/2/3.dc.html).
//  Hidden from VoiceOver; text scale is capped so the art stays intact at AX sizes.
//

import SwiftUI

struct IntroSlideArt: View {

    let slide: IntroSlide

    var body: some View {
        Group {
            switch slide {
            case .wristband: WristbandArt()
            case .rank: RankArt()
            case .friends: FriendsArt()
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityHidden(true)
    }
}

// MARK: - Slide 1

/// V4Intro1: hero wristband centred in the art area, rotated -6deg,
/// drop-shadow 0 22 30 rgba(20,20,24,.18) (radius ~ blur/2, as WelcomeView).
private struct WristbandArt: View {

    private static let sample = Wristband(
        eventName: "Night Fever",
        venueName: "Rogers Place",
        date: Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 11, day: 7))!,
        score: 9,
        serial: 24
    )

    var body: some View {
        WristbandView(wristband: Self.sample, size: .hero, variant: .yours, pageColor: .wbPaper)
            .fixedSize(horizontal: false, vertical: true)
            .rotationEffect(.degrees(-6))
            .shadow(color: Color.wbInk.opacity(0.18), radius: 15, x: 0, y: 22)
            .frame(maxHeight: .infinity)
    }
}

// MARK: - Slide 2

/// V4Intro2: orange "9" numeral with a ranked list beside it.
private struct RankArt: View {

    private struct Row: Identifiable {
        let rank: Int
        let name: String
        let score: Int
        var id: Int { rank }
    }

    private static let rows = [
        Row(rank: 1, name: "Harbor Lights", score: 10),
        Row(rank: 2, name: "Night Fever", score: 9),
        Row(rank: 3, name: "Folk Fest · Day 2", score: 9),
        Row(rank: 4, name: "Big Quiet", score: 9),
    ]

    // V4Intro2 offsets, scaled with the numeral they sit beside.
    @ScaledMetric(relativeTo: .largeTitle) private var numeralTop: CGFloat = 30
    @ScaledMetric(relativeTo: .largeTitle) private var numeralLineHeight: CGFloat = 190
    @ScaledMetric(relativeTo: .largeTitle) private var listLeading: CGFloat = 150
    @ScaledMetric(relativeTo: .largeTitle) private var listTop: CGFloat = 54

    var body: some View {
        ZStack(alignment: .topLeading) {
            Text("9")
                .wbType(.introNumeral)
                .foregroundStyle(Color.wbOrange)
                .frame(height: numeralLineHeight)
                .padding(.top, numeralTop)
            VStack(spacing: 0) {
                ForEach(Self.rows) { row in
                    HStack(spacing: 10) {
                        Text("\(row.rank)")
                            .wbType(.introRank)
                            .foregroundStyle(Color.wbSecondary)
                            .frame(minWidth: 16, alignment: .leading)
                        Text(row.name)
                            .wbType(.importTitle)
                            .foregroundStyle(Color.wbInk)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("\(row.score)")
                            .wbType(.introScore)
                            .foregroundStyle(Color.wbInk)
                    }
                    .padding(.vertical, 11)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(Color.wbHairline).frame(height: 1)
                    }
                }
            }
            .padding(.leading, listLeading)
            .padding(.top, listTop)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: - Slide 3

/// V4Intro3: three friends' wristbands, staggered 0 / 14 / 28pt.
private struct FriendsArt: View {

    private struct Friend: Identifiable {
        let initials: String
        let seedByte: UInt8   // first UUID byte picks the palette pair: peach, blue, green
        let score: Int
        let indent: CGFloat
        var id: String { initials }
    }

    private static let friends = [
        Friend(initials: "MC", seedByte: 0, score: 10, indent: 0),
        Friend(initials: "DP", seedByte: 1, score: 8, indent: 14),
        Friend(initials: "SO", seedByte: 2, score: 9, indent: 28),
    ]

    private static let date = Calendar(identifier: .gregorian)
        .date(from: DateComponents(year: 2026, month: 11, day: 7))!

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Self.friends) { friend in
                HStack(spacing: 10) {
                    InitialsAvatar(
                        initial: friend.initials,
                        seed: UUID(uuid: (friend.seedByte, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)),
                        diameter: 40,
                        type: .introRank
                    )
                    WristbandView(
                        wristband: Wristband(eventName: "Night Fever", venueName: "Rogers Place",
                                             date: Self.date, score: friend.score, serial: nil),
                        size: .row,
                        variant: .friend(ownerFirstName: friend.initials),
                        pageColor: .wbPaper
                    )
                    .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.leading, friend.indent)
            }
        }
        .padding(.top, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

#Preview("IntroSlideArt — wristband") {
    IntroSlideArt(slide: .wristband)
        .padding(Spacing.lg).frame(height: 360).background(Color.wbPaper)
}

#Preview("IntroSlideArt — rank") {
    IntroSlideArt(slide: .rank)
        .padding(Spacing.lg).frame(height: 360).background(Color.wbPaper)
}

#Preview("IntroSlideArt — friends") {
    IntroSlideArt(slide: .friends)
        .padding(Spacing.lg).frame(height: 360).background(Color.wbPaper)
}
