import Supabase
import UIKit

struct EventCover {
    let image: UIImage
    let credit: PhotoCredit?

    struct Source: Decodable {
        let image_url: String?
        let thumb_url: String?
        var image_credit: String?
        var image_credit_url: String?

        var urls: [URL] {
            [image_url, thumb_url].compactMap { value in
                guard let value, let url = URL(string: value), url.scheme == "https",
                      let host = url.host?.lowercased(), !host.isEmpty,
                      url.user == nil, url.password == nil else { return nil }
                return url
            }
        }

        var credit: PhotoCredit? {
            guard let text = image_credit?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty,
                  let page = image_credit_url.flatMap(URL.init(string:)),
                  page.scheme == "https", page.host == "commons.wikimedia.org",
                  page.path.hasPrefix("/wiki/File:") else { return nil }
            return PhotoCredit(text: text, pageURL: page)
        }
    }

    struct Show: Decodable {
        let artist_name: String?
        let category: String?
        let artwork: Source

        init(from decoder: Decoder) throws {
            enum Keys: CodingKey { case artist_name, category }
            let fields = try decoder.container(keyedBy: Keys.self)
            artist_name = try fields.decodeIfPresent(String.self, forKey: .artist_name)
            category = try fields.decodeIfPresent(String.self, forKey: .category)
            artwork = try Source(from: decoder)
        }
    }

    static func load(_ id: UUID) async -> EventCover? {
        guard let client = SupabaseClientProvider.shared else { return nil }
        guard let show: Show = try? await client.from("events")
            .select("artist_name,category,image_url,thumb_url")
            .eq("id", value: id.uuidString).single().execute().value else { return nil }
        return await resolve(show, artist: { key in
            try? await client.from("artists")
                .select("image_url,thumb_url,image_credit,image_credit_url")
                .eq("name_key", value: key).single().execute().value
        }, download: { url in
            guard let (data, response) = try? await URLSession.shared.data(from: url),
                  let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  let image = UIImage(data: data) else { return nil }
            return await image.byPreparingForDisplay()
        })
    }

    static func resolve(_ show: Show, artist: (String) async -> Source?,
                        download: (URL) async -> UIImage?) async -> EventCover? {
        var attempted = Set<URL>()
        func firstImage(_ source: Source) async -> EventCover? {
            for url in source.urls {
                // Wikimedia copies on events have no attribution. Resolve them from the current artist.
                if url.host?.lowercased().hasSuffix(".wikimedia.org") == true && source.credit == nil { continue }
                guard !Task.isCancelled, attempted.insert(url).inserted else { continue }
                if let image = await download(url) { return EventCover(image: image, credit: source.credit) }
            }
            return nil
        }
        if let cover = await firstImage(show.artwork) { return cover }
        guard !Task.isCancelled, show.category == nil || show.category == "concert",
              let name = show.artist_name?.trimmingCharacters(in: .whitespacesAndNewlines),
              !name.isEmpty, let source = await artist(name.lowercased()) else { return nil }
        return await firstImage(source)
    }
}
