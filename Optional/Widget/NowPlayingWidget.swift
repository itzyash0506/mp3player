import WidgetKit
import SwiftUI

struct Entry: TimelineEntry { let date: Date; let title: String; let artist: String; let playing: Bool }

struct Provider: TimelineProvider {
    let group = "group.com.example.mp3player"   // must match the app
    func current() -> Entry {
        let d = UserDefaults(suiteName: group)
        return Entry(date: .now, title: d?.string(forKey: "title") ?? "Nothing playing",
                     artist: d?.string(forKey: "artist") ?? "",
                     playing: d?.bool(forKey: "playing") ?? false)
    }
    func placeholder(in context: Context) -> Entry { Entry(date: .now, title: "Song Title", artist: "Artist", playing: true) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(current()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(Timeline(entries: [current()], policy: .never))   // app reloads it on every change
    }
}

struct WidgetView: View {
    let e: Entry
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: e.playing ? "play.fill" : "pause.fill").font(.footnote).foregroundStyle(.secondary)
            Spacer()
            Text(e.title).font(.headline).lineLimit(2)
            Text(e.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .containerBackground(for: .widget) { Color(.systemBackground) }
    }
}

@main struct NowPlayingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NowPlaying", provider: Provider()) { WidgetView(e: $0) }
            .configurationDisplayName("Now Playing")
            .description("See what's playing.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
