import SwiftUI

enum ArtistHeaderStyle {
    static let height: CGFloat = 160
    static let avatarDiameter: CGFloat = 56
    static let scrim = LinearGradient(
        stops: [
            .init(color: Color.wbInk.opacity(0.16), location: 0),
            .init(color: Color.wbInk.opacity(0.78), location: 0.32),
            .init(color: Color.wbInk.opacity(0.92), location: 1)
        ],
        startPoint: .top, endPoint: .bottom
    )
}
