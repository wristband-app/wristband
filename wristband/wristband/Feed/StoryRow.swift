import SwiftUI

struct StoryRow: View {
    let stories: [DiscoverStory]
    let onSelect: (DiscoverStory) -> Void
    var loader: any WristbandPhotoLoading = WristbandPhotoLoader.shared
    @Environment(\.dynamicTypeSize) private var typeSize

    private let diameter = Spacing.xxl * 2

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text("Recent show photos")
                .wbType(.headline)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, Spacing.lg)
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: Spacing.sm) {
                    ForEach(stories) { story in
                        if let cover = story.photos.first {
                            Button { onSelect(story) } label: {
                                VStack(spacing: Spacing.xs) {
                                    WristbandPhotoTile(path: cover.path, loader: loader)
                                        .frame(width: diameter, height: diameter)
                                        .clipShape(Circle())
                                        .padding(Spacing.xxs)
                                        .overlay(Circle().strokeBorder(Color.wbOrange, lineWidth: StrokeWidth.storyRing))
                                    Text(story.event.artistName ?? story.event.name)
                                        .wbType(.metaStrong)
                                        .multilineTextAlignment(.center)
                                        .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .frame(width: typeSize.isAccessibilitySize ? diameter * 3 : diameter + Spacing.lg)
                            }
                            .buttonStyle(.wbPress)
                            .accessibilityLabel("\(story.event.name) at \(story.event.venueName)")
                            .accessibilityHint("Opens concert photos")
                        }
                    }
                }
                .padding(.horizontal, Spacing.lg)
            }
            .scrollIndicators(.hidden)
        }
        .foregroundStyle(Color.wbInk)
        .padding(.vertical, Spacing.md)
    }
}

#if DEBUG
#Preview("Discover stories") {
    let stories = FeedFixtures.items().map { item in
        DiscoverStory(event: item.event, photos: [
            WristbandPhoto(id: UUID(), wristbandID: item.id, path: "preview", position: 0)
        ])
    }
    StoryRow(stories: stories, onSelect: { _ in }, loader: PreviewPhotoLoader())
}
#endif
