import SwiftUI
import UniformTypeIdentifiers

func fmt(_ t: Double) -> String { let s = Int(max(t, 0)); return String(format: "%d:%02d", s / 60, s % 60) }

enum ArtCache {
    static let cache = NSCache<NSString, UIImage>()
    static func image(for s: Song) -> UIImage? {
        let k = s.id.uuidString as NSString
        if let i = cache.object(forKey: k) { return i }
        guard let i = UIImage(contentsOfFile: s.artURL.path) else { return nil }
        cache.setObject(i, forKey: k); return i
    }
}

struct Art: View {
    var song: Song? = nil
    var size: CGFloat = 44
    var body: some View {
        ZStack {
            Color(.secondarySystemFill)
            if let s = song, let img = ArtCache.image(for: s) { Image(uiImage: img).resizable().scaledToFill() }
            else { Image(systemName: "music.note").font(.system(size: size * 0.35, weight: .light)).foregroundStyle(.secondary) }
        }
        .frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: size * 0.12))
    }
}

struct EditSongView: View {
    @EnvironmentObject var lib: Library
    @Environment(\.dismiss) var dismiss
    @State var song: Song
    @State private var album = ""
    var body: some View {
        NavigationStack {
            Form {
                TextField("Title", text: $song.title)
                TextField("Artist", text: $song.artist)
                TextField("Album", text: $album)
            }
            .navigationTitle("Edit Info").navigationBarTitleDisplayMode(.inline)
            .onAppear { album = song.album ?? "" }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { song.album = album.isEmpty ? nil : album; lib.update(song); dismiss() }
                }
            }
        }
    }
}

struct RootView: View {
    @EnvironmentObject var player: Player
    @EnvironmentObject var lib: Library
    @State private var showNow = false
    var body: some View {
        TabView {
            LibraryView().tabItem { Label("Library", systemImage: "music.note") }
            PlaylistsView().tabItem { Label("Playlists", systemImage: "square.stack") }
            QueueView().tabItem { Label("Queue", systemImage: "list.bullet") }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let s = player.current {
                VStack(spacing: 0) {
                    ProgressView(value: player.time, total: max(player.duration, 1)).progressViewStyle(.linear).scaleEffect(y: 0.5)
                    HStack(spacing: 14) {
                        Art(song: s, size: 38)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(s.title).font(.subheadline).lineLimit(1)
                            Text(s.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        Button { player.toggle() } label: { Image(systemName: player.isPlaying ? "pause" : "play.fill") }
                        Button { player.next() } label: { Image(systemName: "forward.fill") }
                    }
                    .font(.title3).padding(.horizontal, 20).padding(.vertical, 12)
                }
                .background(Color(.systemBackground))
                .contentShape(Rectangle()).onTapGesture { showNow = true }
                .padding(.bottom, 49)
            }
        }
        .sheet(isPresented: $showNow) { NowPlayingView() }
        .onAppear { player.onPlay = { lib.markPlayed($0) } }
    }
}

struct SongRow: View {
    let song: Song; let list: [Song]
    @EnvironmentObject var player: Player
    @EnvironmentObject var lib: Library
    @State private var editing = false
    var body: some View {
        Button { player.play(song, in: list) } label: {
            HStack(spacing: 12) {
                Art(song: song, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title).fontWeight(player.current?.id == song.id ? .semibold : .regular).lineLimit(1)
                    Text(song.subtitle).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                if song.isFav { Image(systemName: "heart.fill").font(.caption).foregroundStyle(.secondary) }
            }
        }
        .listRowSeparator(.hidden)
        .swipeActions(edge: .leading) {
            Button { player.playNext(song) } label: { Label("Next", systemImage: "text.insert") }
            Button { player.enqueue(song) } label: { Label("Queue", systemImage: "text.append") }.tint(.gray)
        }
        .contextMenu {
            Button { lib.toggleFav(song) } label: { Label(song.isFav ? "Unfavorite" : "Favorite", systemImage: song.isFav ? "heart.slash" : "heart") }
            Button { editing = true } label: { Label("Edit Info", systemImage: "pencil") }
            Menu("Add to Playlist") { ForEach(lib.playlists) { p in Button(p.name) { lib.add(song, to: p) } } }
        }
        .sheet(isPresented: $editing) { EditSongView(song: song) }
    }
}

struct LibraryView: View {
    enum Section_: String, CaseIterable { case all = "All", favorites = "Favorites", recent = "Recent" }
    @EnvironmentObject var lib: Library
    @EnvironmentObject var player: Player
    @State private var importing = false
    @State private var downloading = false
    @State private var query = ""
    @State private var tab = Section_.all
    var base: [Song] {
        switch tab {
        case .all: lib.songs
        case .favorites: lib.songs.filter(\.isFav)
        case .recent: lib.recents.compactMap { id in lib.songs.first { $0.id == id } }
        }
    }
    var filtered: [Song] {
        query.isEmpty ? base : base.filter { [$0.title, $0.artist, $0.album ?? ""].contains { $0.localizedCaseInsensitiveContains(query) } }
    }
    var matchingPlaylists: [Playlist] { query.isEmpty ? [] : lib.playlists.filter { $0.name.localizedCaseInsensitiveContains(query) } }
    var body: some View {
        NavigationStack {
            List {
                Picker("", selection: $tab) { ForEach(Section_.allCases, id: \.self) { Text($0.rawValue) } }
                    .pickerStyle(.segmented).listRowSeparator(.hidden).listRowBackground(Color.clear)
                if !matchingPlaylists.isEmpty {
                    Section("Playlists") { ForEach(matchingPlaylists) { p in NavigationLink(value: p) { Text(p.name) } } }
                }
                ForEach(filtered) { SongRow(song: $0, list: filtered) }
                    .onDelete(perform: tab == .all ? { $0.map { filtered[$0] }.forEach(lib.delete) } : nil)
                Color.clear.frame(height: 60).listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            .listStyle(.plain)
            .overlay { if filtered.isEmpty && matchingPlaylists.isEmpty {
                ContentUnavailableView(tab == .all ? "No songs" : "Nothing here", systemImage: "music.note",
                                       description: Text(tab == .all ? "Tap + to import MP3 files." : "Songs will show up here.")) } }
            .searchable(text: $query, prompt: "Songs, artists, albums, playlists")
            .navigationTitle("Library")
            .navigationDestination(for: Playlist.self) { PlaylistDetail(id: $0.id) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Menu { Button { importing = true } label: { Label("Import from Files", systemImage: "folder") }
                          Button { downloading = true } label: { Label("Download from URL", systemImage: "arrow.down.circle") }
                    } label: { Image(systemName: "plus") } }
                ToolbarItem(placement: .topBarLeading) {
                    if !lib.songs.isEmpty { Button { player.shuffle = true; let l = lib.songs.shuffled(); player.play(l[0], in: l) } label: { Image(systemName: "shuffle") } }
                }
            }
            .sheet(isPresented: $downloading) { DownloadView() }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.mp3, .audio], allowsMultipleSelection: true) { r in
                if case .success(let urls) = r { Task { await lib.importFiles(urls) } }
            }
        }
    }
}

struct PlaylistsView: View {
    @EnvironmentObject var lib: Library
    @State private var adding = false
    @State private var renaming: Playlist?
    @State private var name = ""
    @State private var query = ""
    var shown: [Playlist] { query.isEmpty ? lib.playlists : lib.playlists.filter { $0.name.localizedCaseInsensitiveContains(query) } }
    var body: some View {
        NavigationStack {
            List {
                ForEach(shown) { p in
                    NavigationLink(value: p) {
                        HStack { Text(p.name); Spacer(); Text("\(p.songIDs.count)").foregroundStyle(.secondary) }
                    }
                    .listRowSeparator(.hidden)
                    .swipeActions(edge: .leading) { Button("Rename") { name = p.name; renaming = p }.tint(.gray) }
                }.onDelete { idx in let ids = idx.map { shown[$0].id }; lib.playlists.removeAll { ids.contains($0.id) } }
            }
            .listStyle(.plain).searchable(text: $query)
            .overlay { if lib.playlists.isEmpty { ContentUnavailableView("No playlists", systemImage: "square.stack", description: Text("Tap + to create one.")) } }
            .navigationTitle("Playlists")
            .navigationDestination(for: Playlist.self) { PlaylistDetail(id: $0.id) }
            .toolbar { Button { name = ""; adding = true } label: { Image(systemName: "plus") } }
            .alert("New Playlist", isPresented: $adding) {
                TextField("Name", text: $name)
                Button("Create") { if !name.isEmpty { lib.playlists.append(Playlist(name: name)) } }
                Button("Cancel", role: .cancel) {}
            }
            .alert("Rename Playlist", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("Name", text: $name)
                Button("Save") { if let r = renaming, !name.isEmpty { lib.rename(r, to: name) } }
                Button("Cancel", role: .cancel) {}
            }
        }
    }
}

struct PlaylistDetail: View {
    let id: UUID
    @EnvironmentObject var lib: Library
    @EnvironmentObject var player: Player
    @State private var picking = false
    var body: some View {
        if let i = lib.playlists.firstIndex(where: { $0.id == id }) {
            let songs = lib.songs(in: lib.playlists[i])
            List {
                ForEach(songs) { SongRow(song: $0, list: songs) }
                    .onMove { lib.playlists[i].songIDs.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { lib.playlists[i].songIDs.remove(atOffsets: $0) }
                Color.clear.frame(height: 60).listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            .listStyle(.plain)
            .navigationTitle(lib.playlists[i].name).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { if let f = songs.first { player.play(f, in: songs) } } label: { Image(systemName: "play.fill") }
                    Button { picking = true } label: { Image(systemName: "plus") }
                    EditButton()
                }
            }
            .sheet(isPresented: $picking) {
                NavigationStack {
                    List(lib.songs) { s in
                        Button { lib.add(s, to: lib.playlists[i]) } label: {
                            HStack { Text(s.title); Spacer()
                                if lib.playlists[i].songIDs.contains(s.id) { Image(systemName: "checkmark") } }
                        }
                    }
                    .listStyle(.plain).navigationTitle("Add Songs").navigationBarTitleDisplayMode(.inline)
                    .toolbar { Button("Done") { picking = false } }
                }
            }
        }
    }
}

struct QueueView: View {
    @EnvironmentObject var player: Player
    var body: some View {
        NavigationStack {
            List {
                if let c = player.current { Section("Now Playing") { SongRow(song: c, list: [c]) } }
                Section("Up Next") {
                    ForEach(player.upNext) { SongRow(song: $0, list: player.upNext) }
                        .onMove { player.upNext.move(fromOffsets: $0, toOffset: $1) }
                        .onDelete { player.upNext.remove(atOffsets: $0) }
                }
                Color.clear.frame(height: 60).listRowBackground(Color.clear)
            }
            .listStyle(.plain)
            .overlay { if player.upNext.isEmpty && player.current == nil { ContentUnavailableView("Queue is empty", systemImage: "list.bullet", description: Text("Swipe a song right to add it.")) } }
            .navigationTitle("Queue").toolbar { EditButton() }
        }
    }
}

struct NowPlayingView: View {
    @EnvironmentObject var player: Player
    @EnvironmentObject var lib: Library
    @State private var scrub: Double?
    let speeds: [Float] = [0.5, 0.75, 1, 1.25, 1.5, 2]
    var body: some View {
        let song = lib.songs.first { $0.id == player.current?.id } ?? player.current
        VStack(spacing: 0) {
            Spacer()
            Art(song: song, size: 290)
            Spacer()
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(song?.title ?? "").font(.title3.weight(.semibold)).lineLimit(1)
                    Text(song?.subtitle ?? "").foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                if let s = song { Button { lib.toggleFav(s) } label: { Image(systemName: s.isFav ? "heart.fill" : "heart").font(.title3) } }
            }
            Slider(value: Binding(get: { scrub ?? player.time }, set: { scrub = $0 }), in: 0...max(player.duration, 1)) { editing in
                if !editing, let s = scrub { player.seek(s); scrub = nil }
            }.padding(.top, 20)
            HStack { Text(fmt(scrub ?? player.time)); Spacer(); Text(fmt(player.duration)) }
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            HStack {
                Button { player.previous() } label: { Image(systemName: "backward.fill").font(.title2) }
                Spacer()
                Button { player.toggle() } label: { Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 44)) }
                Spacer()
                Button { player.next() } label: { Image(systemName: "forward.fill").font(.title2) }
            }.padding(.horizontal, 36).padding(.vertical, 28)
            HStack {
                Button { player.shuffle.toggle() } label: { Image(systemName: "shuffle").opacity(player.shuffle ? 1 : 0.35) }
                Spacer()
                Button { player.loop = player.loop.next } label: { Image(systemName: player.loop.icon).opacity(player.loop == .off ? 0.35 : 1) }
                Spacer()
                Menu {
                    Picker("Speed", selection: $player.rate) { ForEach(speeds, id: \.self) { Text(String(format: "%g×", $0)).tag($0) } }
                } label: { Text(String(format: "%g×", player.rate)).font(.subheadline.monospacedDigit()) }
            }.font(.title3).padding(.horizontal, 12).padding(.bottom, 24)
        }
        .padding(.horizontal, 28)
        .presentationDragIndicator(.visible)
    }
}

struct DownloadView: View {
    @EnvironmentObject var lib: Library
    @Environment(\.dismiss) var dismiss
    @State private var link = ""
    @State private var busy = false
    @State private var error: String?
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("https://example.com/song.mp3", text: $link)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Paste from Clipboard") { link = UIPasteboard.general.string ?? link }
                } footer: { Text("Only download files you have the right to use.") }
                if busy { HStack(spacing: 10) { ProgressView(); Text("Downloading…").foregroundStyle(.secondary) } }
                if let error { Text(error).font(.footnote).foregroundStyle(.red) }
            }
            .navigationTitle("Download MP3").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Download") {
                        busy = true; error = nil
                        Task {
                            do { try await lib.download(from: link); dismiss() }
                            catch { self.error = error.localizedDescription }
                            busy = false
                        }
                    }.disabled(link.isEmpty || busy)
                }
            }
        }
    }
}
