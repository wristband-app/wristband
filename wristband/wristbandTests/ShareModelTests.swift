//
//  ShareModelTests.swift
//  wristbandTests
//
//  F8-01: ShareLayout order, labels, content flags and string helpers.
//

import Testing
import Foundation
import UIKit
@testable import wristband

@MainActor
@Suite("ShareModel")
struct ShareModelTests {

    private static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private static let nov7 = utc.date(from: DateComponents(year: 2026, month: 11, day: 7, hour: 12))!

    private func wristband(score: Int?) -> Wristband {
        Wristband(eventName: "Night Fever", venueName: "Rogers Place", date: Self.nov7, score: score, serial: 24)
    }

    @Test("layouts are wristband, score, mini in that order")
    func order() {
        #expect(ShareLayout.allCases == [.wristband, .score, .mini])
    }

    @Test("accessibility labels")
    func labels() {
        #expect(ShareLayout.allCases.map(\.accessibilityLabel) == [
            "Layout: wristband", "Layout: score", "Layout: mini wristband",
        ])
    }

    @Test("score shows only when there is a score")
    func scoreFlag() {
        #expect(ShareLayout.score.showsScore(for: wristband(score: 9)))
        #expect(!ShareLayout.score.showsScore(for: wristband(score: nil)))
    }

    @Test("scoreMeta and miniDate strings")
    func strings() {
        #expect(ShareLayout.scoreMeta(venue: "Rogers Place", date: Self.nov7, calendar: Self.utc) == "Rogers Place · Nov 7, 2026")
        #expect(ShareLayout.miniDate(Self.nov7, calendar: Self.utc) == "NOV 07 2026")
    }

    @Test("file name is a slug of the event name")
    func fileName() {
        let image = SharedStoryImage(data: Data(), uiImage: UIImage(), eventName: "Folk Fest · Day 2")
        #expect(image.fileName == "wristband-folk-fest-day-2.png")
        #expect(SharedStoryImage(data: Data(), uiImage: UIImage(), eventName: "···").fileName == "wristband-share.png")
    }
}
