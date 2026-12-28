import CoreGraphics
import Testing
@testable import wristband

@MainActor
@Suite("WristbandPhotoTile")
struct WristbandPhotoTileTests {

    private let tile = CGSize(width: 400, height: 500)

    @Test("a photo keeps its shape and covers the tile", arguments: [
        (CGSize(width: 1600, height: 1200), CGSize(width: 1334, height: 1000)),
        (CGSize(width: 1200, height: 1600), CGSize(width: 800, height: 1067)),
    ])
    func covers(photo: CGSize, expected: CGSize) {
        #expect(WristbandPhotoTile.pixelSize(of: photo, filling: tile, scale: 2) == expected)
    }

    @Test("a small photo is never scaled up")
    func small() {
        let photo = CGSize(width: 300, height: 300)
        #expect(WristbandPhotoTile.pixelSize(of: photo, filling: tile, scale: 3) == photo)
    }
}
