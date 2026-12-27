//
//  ShareModelTests.swift
//  wristbandTests
//
//  Which stickers are offered, and the export file name.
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

    @Test("Stack needs a stack and Score needs a score")
    func available() {
        let bands = [WristbandTower.Band(id: UUID(), style: BandStyle(seed: "a"))]
        #expect(ShareLayout.available(for: wristband(score: 9), bands: bands) == [.band, .stack, .score])
        #expect(ShareLayout.available(for: wristband(score: 9), bands: []) == [.band, .score])
        #expect(ShareLayout.available(for: wristband(score: nil), bands: []) == [.band])
    }

    @Test("file name is a slug of the event name")
    func fileName() {
        let image = SharedStoryImage(data: Data(), uiImage: UIImage(), eventName: "Folk Fest · Day 2")
        #expect(image.fileName == "wristband-folk-fest-day-2.png")
        #expect(SharedStoryImage(data: Data(), uiImage: UIImage(), eventName: "···").fileName == "wristband-share.png")
    }
}
