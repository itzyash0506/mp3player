import AVFoundation
import MediaPlayer

enum LoopMode: CaseIterable {
    case off, all, one
    var icon: String { self == .one ? "repeat.1" : "repeat" }
    var next: LoopMode { self == .off ? .all : (self == .all ? .one : .off) }
}

@MainActor final class Player: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var current: Song?
    @Published var isPlaying = false
    @Published var time = 0.0
    @Published var duration = 0.0
    @Published var rate: Float = 1.0 { didSet { engine?.rate = rate } }
    @Published var loop: LoopMode = .off { didSet { engine?.numberOfLoops = loop == .one ? -1 : 0 } }
    @Published var upNext: [Song] = []
    @Published var shuffle = false
    var onPlay: ((Song) -> Void)?

    private var context: [Song] = []
    private var idx = 0
    private var engine: AVAudioPlayer?
    private var timer: Timer?

    override init() {
        super.init()
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in Task { @MainActor in self?.toggle() }; return .success }
        c.pauseCommand.addTarget { [weak self] _ in Task { @MainActor in self?.toggle() }; return .success }
        c.nextTrackCommand.addTarget { [weak self] _ in Task { @MainActor in self?.next() }; return .success }
        c.previousTrackCommand.addTarget { [weak self] _ in Task { @MainActor in self?.previous() }; return .success }
        c.changePlaybackPositionCommand.addTarget { [weak self] e in
            let t = (e as? MPChangePlaybackPositionCommandEvent)?.positionTime ?? 0
            Task { @MainActor in self?.seek(t) }; return .success
        }
    }

    // MARK: Controls
    func play(_ song: Song, in list: [Song]) {
        context = list; idx = list.firstIndex(of: song) ?? 0; start(song)
    }
    func playNext(_ s: Song) { upNext.insert(s, at: 0) }
    func enqueue(_ s: Song) { upNext.append(s) }

    func toggle() {
        guard let e = engine else { return }
        if e.isPlaying { e.pause() } else { e.play() }
        isPlaying = e.isPlaying; publish()
    }
    func seek(_ t: Double) { engine?.currentTime = t; time = t; publish() }

    func next(auto: Bool = false) {
        if !upNext.isEmpty { start(upNext.removeFirst()); return }
        guard !context.isEmpty else { return }
        if shuffle, context.count > 1 { idx = (0..<context.count).filter { $0 != idx }.randomElement()! }
        else if idx + 1 < context.count { idx += 1 }
        else if loop == .all || !auto { idx = 0 }
        else { engine?.stop(); isPlaying = false; time = 0; publish(); return }
        start(context[idx])
    }
    func previous() {
        if time > 3 || idx == 0 { seek(0) } else { idx -= 1; start(context[idx]) }
    }

    // MARK: Internals
    private func start(_ s: Song) {
        guard let p = try? AVAudioPlayer(contentsOf: s.url) else { return }
        p.enableRate = true; p.rate = rate
        p.numberOfLoops = loop == .one ? -1 : 0
        p.delegate = self; p.prepareToPlay(); p.play()
        engine = p; current = s; duration = p.duration; time = 0; isPlaying = true
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in if let e = self?.engine { self?.time = e.currentTime } }
        }
        publish(); onPlay?(s)
    }
    nonisolated func audioPlayerDidFinishPlaying(_ p: AVAudioPlayer, successfully: Bool) {
        Task { @MainActor in self.next(auto: true) }
    }
    private func publish() {
        guard let s = current else { return }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: s.title, MPMediaItemPropertyArtist: s.artist,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: time,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? Double(rate) : 0
        ]
    }
}
