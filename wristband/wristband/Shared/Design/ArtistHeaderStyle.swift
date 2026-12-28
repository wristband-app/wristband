import SwiftUI

enum ArtistHeaderStyle {
    static let height: CGFloat = 260
    static let avatarDiameter: CGFloat = 56
    /// Dark only behind the words, so the photo shows above them.
    static let scrim = gradient([(0.12, 0), (0.12, 0.28), (0.74, 0.52), (0.92, 1)])
    /// At accessibility sizes the words fill the banner, so all of it is dark.
    static let fullScrim = gradient([(0.16, 0), (0.78, 0.32), (0.92, 1)])

    private static func gradient(_ stops: [(opacity: Double, location: CGFloat)]) -> LinearGradient {
        LinearGradient(
            stops: stops.map { .init(color: Color.wbInk.opacity($0.opacity), location: $0.location) },
            startPoint: .top, endPoint: .bottom
        )
    }
}
