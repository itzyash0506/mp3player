import SwiftUI
import AVFoundation

enum Paths {
    static let songs: URL = {
        let d = URL.documentsDirectory.appending(path: "Songs")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()
    static let db = URL.documentsDirectory.appending(path: "library.json")
}

struct Song: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var artist: String
    var fileName: String
    var duration: Double
    var album: String?
    var fav: Bool?
    var isFav: Bool { fav ?? false }
    var url: URL { Paths.songs.appending(path: fileName) }
    var artURL: URL { Paths.songs.appending(path: "\(id.uuidString).art") }
    var subtitle: String { artist + (album.map { " · \($0)" } ?? "") }
}

struct Playlist: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var songIDs: [UUID] = []
}

@MainActor final class Library: ObservableObject {
    struct Saved: Codable { var songs: [Song]; var playlists: [Playlist]; var recents: [UUID]? }
    @Published var songs: [Song] = [] { didSet { save() } }
    @Published var playlists: [Playlist] = [] { didSet { save() } }
    @Published var recents: [UUID] = [] { didSet { save() } }

    init() {
        if let d = try? Data(contentsOf: Paths.db), let s = try? JSONDecoder().decode(Saved.self, from: d) {
            songs = s.songs; playlists = s.playlists; recents = s.recents ?? []
        }
    }
    private func save() {
        try? JSONEncoder().encode(Saved(songs: songs, playlists: playlists, recents: recents)).write(to: Paths.db)
    }
    func songs(in p: Playlist) -> [Song] { p.songIDs.compactMap { id in songs.first { $0.id == id } } }

    @discardableResult func importFiles(_ urls: [URL]) async -> Int {
        var added = 0
        for u in urls {
            let ok = u.startAccessingSecurityScopedResource()
            defer { if ok { u.stopAccessingSecurityScopedResource() } }
            let name = UUID().uuidString + "." + u.pathExtension
            let dest = Paths.songs.appending(path: name)
            guard (try? FileManager.default.copyItem(at: u, to: dest)) != nil else { continue }
            let asset = AVURLAsset(url: dest)
            var song = Song(title: u.deletingPathExtension().lastPathComponent, artist: "Unknown Artist", fileName: name, duration: 0)
            var art: Data?
            if let items = try? await asset.load(.commonMetadata) {
                for item in items {
                    guard let k = item.commonKey?.rawValue else { continue }
                    if k == "artwork" { art = try? await item.load(.dataValue); continue }
                    guard let v = try? await item.load(.stringValue) else { continue }
                    if k == "title" { song.title = v }
                    if k == "artist" { song.artist = v }
                    if k == "albumName" { song.album = v }
                }
            }
            song.duration = (try? await asset.load(.duration).seconds) ?? 0
            guard song.duration > 0 else { try? FileManager.default.removeItem(at: dest); continue }
            if let art { try? art.write(to: song.artURL) }
            songs.append(song); added += 1
        }
        return added
    }

    enum DownloadError: LocalizedError {
        case badURL, http(Int), notAudio
        var errorDescription: String? {
            switch self {
            case .badURL: "Enter a valid http(s) link."
            case .http(let c): "The server returned an error (\(c))."
            case .notAudio: "That link isn't a playable audio file."
            }
        }
    }

    func download(from string: String) async throws {
        guard let url = URL(string: string.trimmingCharacters(in: .whitespacesAndNewlines)),
              ["http", "https"].contains(url.scheme?.lowercased()) else { throw DownloadError.badURL }
        let (tmp, resp) = try await URLSession.shared.download(from: url)
        if let h = resp as? HTTPURLResponse, !(200..<300).contains(h.statusCode) { throw DownloadError.http(h.statusCode) }
        var name = url.lastPathComponent.removingPercentEncoding ?? "download"
        if URL(filePath: name).pathExtension.isEmpty { name += ".mp3" }
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appending(path: name)
        try FileManager.default.moveItem(at: tmp, to: file)
        if await importFiles([file]) == 0 { throw DownloadError.notAudio }
    }
    func delete(_ s: Song) {
        try? FileManager.default.removeItem(at: s.url)
        try? FileManager.default.removeItem(at: s.artURL)
        songs.removeAll { $0.id == s.id }
        recents.removeAll { $0 == s.id }
        for i in playlists.indices { playlists[i].songIDs.removeAll { $0 == s.id } }
    }
    func add(_ s: Song, to p: Playlist) {
        guard let i = playlists.firstIndex(of: p), !playlists[i].songIDs.contains(s.id) else { return }
        playlists[i].songIDs.append(s.id)
    }
    func update(_ s: Song) { if let i = songs.firstIndex(where: { $0.id == s.id }) { songs[i] = s } }
    func toggleFav(_ s: Song) { if let i = songs.firstIndex(where: { $0.id == s.id }) { songs[i].fav = !songs[i].isFav } }
    func markPlayed(_ s: Song) { recents.removeAll { $0 == s.id }; recents.insert(s.id, at: 0); recents = Array(recents.prefix(50)) }
    func rename(_ p: Playlist, to name: String) { if let i = playlists.firstIndex(of: p) { playlists[i].name = name } }
}
