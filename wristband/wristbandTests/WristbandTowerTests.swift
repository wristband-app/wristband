import CoreGraphics
import Testing
@testable import wristband

@Suite("WristbandTower") @MainActor
struct WristbandTowerTests {

    @Test("a lone band sits on the centre line, whichever seat it has")
    func loneBand() {
        #expect(WristbandTower.centring(seats: 0..<1) == 0)
        #expect(WristbandTower.centring(seats: 1..<2) == -5)
        #expect(WristbandTower.centring(seats: 0..<0) == 0)
    }

    @Test("the widest left and right leans end up equally far from the centre")
    func pile() {
        // Seats 0...3 lean 0, 5, -4, 3.
        #expect(WristbandTower.centring(seats: 0..<4) == -0.5)
        // Leans repeat every twelve bands.
        #expect(WristbandTower.centring(seats: 12..<16) == -0.5)
    }
}
