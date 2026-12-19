import Testing
import UIKit
@testable import wristband

@MainActor
struct EventCoverTests {
    private func show(_ json: String) throws -> EventCover.Show {
        try JSONDecoder().decode(EventCover.Show.self, from: Data(json.utf8))
    }

    @Test func eventThumbnailBeforeArtist() async throws {
        let row = try show(#"{"image_url":"https://example.org/full","thumb_url":"https://example.org/thumb","artist_name":"Act"}"#)
        var paths: [String] = []
        let cover = await EventCover.resolve(row, artist: { _ in
            Issue.record("Unnecessary artist lookup")
            return nil
        }, download: { url in
            paths.append(url.path)
            return url.path == "/thumb" ? UIImage() : nil
        })
        #expect(paths == ["/full", "/thumb"])
        #expect(cover != nil)
    }

    @Test func brokenEventUsesCreditedArtistAndSkipsDuplicateURL() async throws {
        let row = try show(#"{"image_url":"https://example.org/bad","thumb_url":"https://example.org/bad","artist_name":"Act"}"#)
        var paths: [String] = []
        let cover = await EventCover.resolve(row, artist: { key in
            #expect(key == "act")
            return EventCover.Source(image_url: "https://upload.wikimedia.org/act.jpg", thumb_url: nil,
                                     image_credit: "Name · CC BY", image_credit_url: "https://commons.wikimedia.org/wiki/File:Act.jpg")
        }, download: { url in
            paths.append(url.path)
            return url.path == "/bad" ? nil : UIImage()
        })
        #expect(paths == ["/bad", "/act.jpg"])
        #expect(cover?.credit?.text == "Name · CC BY")
    }

    @Test func noFestivalPortraitOrUncreditedCopy() async throws {
        let row = try show(#"{"image_url":"https://upload.wikimedia.org/stale","thumb_url":"http://example.org/bad","artist_name":"Act","category":"festival"}"#)
        let cover = await EventCover.resolve(row, artist: { _ in
            Issue.record("Unexpected festival portrait")
            return nil
        }, download: { _ in
            Issue.record("Invalid photo requested")
            return nil
        })
        #expect(cover == nil)
    }
}
