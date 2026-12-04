import Foundation
import Observation
import UIKit
import SwiftUI

/// A home-screen photo from Unsplash — either bundled (Resources/Photos) or fetched with the Unsplash API.
struct ShioriPhoto: Codable, Identifiable, Hashable {
    let id: String
    let author: String
    let username: String
    let location: String?
    /// Hotlinked image URL returned by the API; nil for bundled photos
    var remote: URL? = nil
    var downloadLocation: URL? = nil

    private static let utm = "utm_source=shiori&utm_medium=referral"
    var profileURL: URL { URL(string: "https://unsplash.com/@\(username)?\(Self.utm)")! }
    var pageURL: URL { URL(string: "https://unsplash.com/photos/\(id)?\(Self.utm)")! }
    static let unsplashURL = URL(string: "https://unsplash.com/?\(utm)")!
}

@Observable
final class PhotoStore {
    private(set) var current: ShioriPhoto
    private(set) var image: UIImage?
    /// Tiny copy for the blurred backdrop behind study screens
    private(set) var thumb: UIImage?
    /// Colours of the current photo; drives the background of every screen (see `Themed`)
    private(set) var palette: PhotoPalette? = UserDefaults.standard.data(forKey: "photoPalette")
        .flatMap { try? JSONDecoder().decode(PhotoPalette.self, from: $0) }
    private(set) var status: String?
    private(set) var fetching = false
    /// Every photo the home screen can page through: fetched first, then bundled.
    private(set) var all: [ShioriPhoto] = []

    var currentIndex: Int { all.firstIndex(of: current) ?? 0 }

    var hasAPIKey: Bool { accessKey != nil }
    var fetchedCount: Int { state.fetched.count }

    @ObservationIgnored private let accessKey: String?
    @ObservationIgnored private let stateURL: URL
    @ObservationIgnored private var state: SavedState
    @ObservationIgnored private let bundled: [ShioriPhoto]
    @ObservationIgnored private let http: URLSession
    /// Decoded full-screen images (~20MB each), so swiping back and forth stays smooth.
    @ObservationIgnored private let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 5
        return c
    }()

    private struct SavedState: Codable {
        var fetched: [ShioriPhoto] = []
        var lastFetch: Date?
        var offset = 0
        var reported: Set<String> = []
    }

    /// Fresh, bright Japan — rotated between fetches.
    private static let queries = [
        "japan summer", "kyoto spring", "japanese countryside", "mount fuji", "japan cherry blossom",
        "japan sea", "japan train", "japan street", "japanese garden",
    ]


    init() {
        let raw = (Bundle.main.object(forInfoDictionaryKey: "UnsplashAccessKey") as? String ?? "")
            .trimmingCharacters(in: .whitespaces)
        accessKey = raw.isEmpty || raw.hasPrefix("$(") || raw.hasPrefix("paste_") ? nil : raw

        if let url = Bundle.main.url(forResource: "photos", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let list = try? JSONDecoder().decode([ShioriPhoto].self, from: data) {
            bundled = list
        } else {
            bundled = []
        }

        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        stateURL = dir.appendingPathComponent("photos-state.json")
        state = (try? Data(contentsOf: stateURL)).flatMap { try? JSONDecoder.iso.decode(SavedState.self, from: $0) }
            ?? SavedState()

        let config = URLSessionConfiguration.default
        config.urlCache = URLCache(memoryCapacity: 30 << 20, diskCapacity: 300 << 20)
        config.requestCachePolicy = .returnCacheDataElseLoad
        http = URLSession(configuration: config)

        current = bundled.first ?? ShioriPhoto(id: "", author: "", username: "", location: nil)
        all = state.fetched + bundled
        current = pick()
        Task {
            await loadImage()
            prefetchNeighbors()
            await refreshIfNeeded()
        }
    }

    // MARK: Rotation

    /// A new photo each day; swiping on the home screen moves along the rotation.
    private func pick() -> ShioriPhoto {
        guard !all.isEmpty else { return current }
        return all[(Self.day + state.offset) % all.count]
    }

    private static var day: Int { Calendar.current.ordinality(of: .day, in: .era, for: .now) ?? 0 }

    /// Show the photo at `index` (wraps around) and remember it as today's choice.
    func select(_ index: Int) {
        let n = all.count
        guard n > 0 else { return }
        let i = (index % n + n) % n
        guard all[i] != current else { return }
        state.offset = ((i - Self.day) % n + n) % n
        persist()
        current = all[i]
        Task { await loadImage() }
        prefetchNeighbors()
    }

    /// Decode the photos on either side ahead of time so a swipe never shows an empty page.
    private func prefetchNeighbors() {
        let n = all.count
        guard n > 1 else { return }
        let i = currentIndex
        for j in [i + 1, i - 1] {
            let photo = all[(j % n + n) % n]
            if cache.object(forKey: photo.id as NSString) == nil {
                Task { _ = await image(for: photo) }
            }
        }
    }

    func cachedImage(for photo: ShioriPhoto) -> UIImage? {
        cache.object(forKey: photo.id as NSString)
    }

    private func currentIndexOf(_ photo: ShioriPhoto) -> Int { all.firstIndex(of: photo) ?? 0 }

    private func persist() {
        if let data = try? JSONEncoder.iso.encode(state) { try? data.write(to: stateURL, options: .atomic) }
    }

    // MARK: Images

    /// Full-screen image for a photo: bundled file, or the hotlinked Unsplash URL (disk-cached by URLCache).
    func image(for photo: ShioriPhoto) async -> UIImage? {
        if let hit = cache.object(forKey: photo.id as NSString) { return hit }
        var img: UIImage?
        if let remote = photo.remote {
            if let r = try? await http.data(from: remote) { img = UIImage(data: r.0) }
        } else if let url = Bundle.main.url(forResource: photo.id, withExtension: "jpg") {
            img = UIImage(contentsOfFile: url.path)
        }
        guard let img else { return nil }
        let prepared = await img.byPreparingForDisplay() ?? img
        cache.setObject(prepared, forKey: photo.id as NSString)
        return prepared
    }

    func loadImage() async {
        let photo = current
        guard let img = await image(for: photo) else { return }
        let small = await img.byPreparingThumbnail(ofSize: CGSize(width: 54, height: 117))
        guard photo == current else { return }
        image = img
        thumb = small ?? img
        if let p = PhotoPalette.from(small ?? img), p != palette {
            withAnimation(.smooth(duration: 0.8)) { palette = p }
            UserDefaults.standard.set(try? JSONEncoder().encode(p), forKey: "photoPalette")
        }
        reportUse(photo)
    }

    /// Unsplash API guideline: hit the photo's download endpoint when it is used.
    private func reportUse(_ photo: ShioriPhoto) {
        guard let key = accessKey, let dl = photo.downloadLocation, !state.reported.contains(photo.id) else { return }
        state.reported.insert(photo.id)
        persist()
        var req = URLRequest(url: dl)
        req.setValue("Client-ID \(key)", forHTTPHeaderField: "Authorization")
        Task { _ = try? await URLSession.shared.data(for: req) }
    }

    // MARK: Unsplash API

    private struct APIPhoto: Decodable {
        struct URLs: Decodable { let raw: String }
        struct User: Decodable { let name: String; let username: String }
        struct Location: Decodable { let name: String? }
        struct Links: Decodable { let download_location: String }
        let id: String
        let urls: URLs
        let user: User
        let location: Location?
        let links: Links
    }

    /// Fetch a new batch every few days (demo API keys allow 50 requests an hour — we use one).
    func refreshIfNeeded(force: Bool = false) async {
        guard let key = accessKey, !fetching else { return }
        if !force, let last = state.lastFetch, Date.now.timeIntervalSince(last) < 3 * 24 * 3600, state.fetched.count >= 10 {
            return
        }
        fetching = true
        defer { fetching = false }
        var comps = URLComponents(string: "https://api.unsplash.com/photos/random")!
        comps.queryItems = [
            URLQueryItem(name: "count", value: "15"),
            URLQueryItem(name: "orientation", value: "portrait"),
            URLQueryItem(name: "content_filter", value: "high"),
            URLQueryItem(name: "query", value: Self.queries.randomElement()),
        ]
        var req = URLRequest(url: comps.url!)
        req.setValue("Client-ID \(key)", forHTTPHeaderField: "Authorization")
        req.setValue("v1", forHTTPHeaderField: "Accept-Version")
        req.cachePolicy = .reloadIgnoringLocalCacheData
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            guard code == 200 else {
                status = code == 401 ? "Access Key が無効です" : "Unsplash エラー (\(code))"
                return
            }
            let photos = try JSONDecoder().decode([APIPhoto].self, from: data).compactMap { p -> ShioriPhoto? in
                guard var c = URLComponents(string: p.urls.raw) else { return nil }
                c.queryItems = (c.queryItems ?? []) + [
                    URLQueryItem(name: "h", value: "2600"), URLQueryItem(name: "q", value: "75"),
                    URLQueryItem(name: "fm", value: "jpg"), URLQueryItem(name: "fit", value: "max"),
                ]
                return ShioriPhoto(id: p.id, author: p.user.name, username: p.user.username,
                                   location: p.location?.name, remote: c.url,
                                   downloadLocation: URL(string: p.links.download_location))
            }
            var seen = Set<String>()
            state.fetched = (photos + state.fetched).filter { seen.insert($0.id).inserted }.prefix(45).map { $0 }
            state.lastFetch = .now
            status = nil
            let shown = current
            all = state.fetched + bundled
            if force, let first = photos.first {
                select(all.firstIndex(of: first) ?? 0)
            } else {
                // keep showing the same photo even though the list grew
                state.offset = ((currentIndexOf(shown) - Self.day) % all.count + all.count) % all.count
            }
            persist()
        } catch {
            status = "写真を取得できませんでした"
        }
    }
}
