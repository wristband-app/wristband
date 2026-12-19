import SwiftUI

struct ExploreArtwork<Content: View>: View {
    let event: ExploreEvent
    let url: URL
    @ViewBuilder let content: (AsyncImagePhase) -> Content

    var body: some View {
        AsyncImage(url: url) { phase in
            if case .failure = phase, let alternate = event.alternateImageURL(after: url) {
                AsyncImage(url: alternate, content: content)
            } else {
                content(phase)
            }
        }
        .id(url)
    }
}

#if DEBUG
#Preview("Artwork with a missing thumbnail") {
    var event = ExploreFixtures.creditedPhoto
    let missing = URL(fileURLWithPath: "/missing.jpg")
    event.thumbURL = missing
    return ExploreArtwork(event: event, url: missing) { phase in
        if let image = phase.image {
            image.resizable().scaledToFit()
        } else {
            ExplorePosterBackground()
        }
    }
}
#endif
