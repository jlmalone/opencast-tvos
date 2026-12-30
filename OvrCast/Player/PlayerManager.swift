import AVFoundation
import AVKit
import Observation

// MARK: - Player Backend

enum PlayerBackend {
    case avPlayer    // HLS, MP4, MOV, audio
    case vlc         // MKV, WebM, AVI, HEVC, everything else
    case image       // PNG, JPEG, etc.
    case webrtc      // WHEP screen mirroring (VP8 via WebRTC)
}

// MARK: - PlayerManager

/// Wraps AVPlayer + VLCMediaPlayer and tracks playback state for the FCast receiver.
/// Routes media to the correct backend based on container MIME type.
/// All methods must be called on the main actor.
@MainActor
@Observable
class PlayerManager {

    // MARK: - Observed State

    var playbackState: PlaybackState = .idle
    private(set) var blueJayPlaybackID: UUID?
    var caption: BlueJayCaption?
    private var transportObservation: NSKeyValueObservation?
    var currentTime: Double = 0
    var duration: Double = 0
    private(set) var volume: Double = 1.0
    private(set) var volumeNotice: VolumeNotice?
    private var outputObservation: NSKeyValueObservation?
    private var audioSessionFailed = false

    var audioStatus: String? {
        guard activeBackend == .avPlayer, let item = avPlayer.currentItem,
              item.status == .readyToPlay, isPresenting else { return nil }
        let audio = item.tracks.filter { $0.assetTrack?.mediaType == .audio }
        if audio.isEmpty && item.tracks.contains(where: { $0.assetTrack?.mediaType == .video }) { return "silent" }
        if avPlayer.isMuted || volume == 0 { return "muted" }
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        if audioSessionFailed || outputs.isEmpty { return "unavailable" }
        guard audio.contains(where: { $0.isEnabled }) else { return nil }
        return outputs.contains { [.headphones, .bluetoothA2DP, .bluetoothLE].contains($0.portType) }
            ? "headphones" : "tv"
    }

    private func activateMovieAudio() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .moviePlayback)
            try session.setActive(true)
            audioSessionFailed = false
        } catch {
            audioSessionFailed = true
        }
    }

    @objc private func routeChanged(_ event: Notification) {
        guard let reason = event.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              reason == AVAudioSession.RouteChangeReason.newDeviceAvailable.rawValue else { return }
        Task { @MainActor [weak self] in
            guard let self, self.isPresenting, self.activeBackend == .avPlayer else { return }
            self.activateMovieAudio()
            self.onStateChange?()
        }
    }

    struct VolumeNotice: Identifiable {
        let id = UUID()
        let label: String
        let level: Double
    }
    var speed: Double = 1.0
    var isPresenting: Bool = false
    var activeBackend: PlayerBackend = .avPlayer
    /// Non-nil when the last play attempt failed. Shown in IdleView, auto-cleared after display.
    var lastError: String?

    // MARK: - Image State

    var imageURL: URL?

    // MARK: - Playlist

    var playlist: [PlayMessage] = []

    // MARK: - AVPlayer

    let avPlayer = AVPlayer()

    // MARK: - VLC

    var vlcPlayer: VLCMediaPlayer?

    // MARK: - WebRTC / WHEP

    var whepClient: WHEPClient?

    // MARK: - Internal

    nonisolated(unsafe) private var timeObserver: Any?
    nonisolated(unsafe) private var statusObservation: NSKeyValueObservation?
    private var vlcDelegate: VLCDelegateProxy?

    /// Called on any state/position change so FCastServer can broadcast updates.
    var onStateChange: (() -> Void)?
    /// Called on AVPlayer load failure so FCastServer can send PlaybackError to sender.
    var onPlaybackError: ((String) -> Void)?

    /// Reject non-finite or out-of-range seek targets before VLC/AVPlayer conversion.
    private func boundedSeekSeconds(_ seconds: Double) -> Double? {
        guard seconds.isFinite, seconds >= 0 else { return nil }
        return seconds
    }

    private func vlcSeekMilliseconds(from seconds: Double) -> Int32? {
        guard let bounded = boundedSeekSeconds(seconds) else { return nil }
        let milliseconds = bounded * 1000
        guard milliseconds.isFinite, milliseconds <= Double(Int32.max) else { return nil }
        return Int32(milliseconds)
    }

    // MARK: - Init / Deinit

    init() {
        setupTimeObserver()
        NotificationCenter.default.addObserver(self, selector: #selector(routeChanged(_:)),
            name: AVAudioSession.routeChangeNotification, object: AVAudioSession.sharedInstance())
        outputObservation = AVAudioSession.sharedInstance().observe(\.outputVolume, options: [.new]) { [weak self] _, change in
            guard let level = change.newValue else { return }
            Task { @MainActor [weak self] in
                guard let self, self.isPresenting else { return }
                self.volumeNotice = VolumeNotice(label: "Audio output", level: Double(level))
            }
        }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(playerItemDidEnd(_:)),
            name: .AVPlayerItemDidPlayToEndTime,
            object: nil
        )
    }

    deinit {
        if let timeObserver {
            avPlayer.removeTimeObserver(timeObserver)
        }
    }

    // MARK: - Setup

    private func setupTimeObserver() {
        timeObserver = avPlayer.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            Task { @MainActor [weak self] in
                guard let self, self.activeBackend == .avPlayer else { return }
                let seconds = time.seconds
                self.currentTime = seconds.isNaN || seconds.isInfinite ? 0 : seconds
                if let dur = self.avPlayer.currentItem?.duration, dur.isNumeric {
                    self.duration = dur.seconds
                }
                self.onStateChange?()
            }
        }
    }

    @objc private func playerItemDidEnd(_ notification: Notification) {
        guard activeBackend == .avPlayer,
              let item = notification.object as? AVPlayerItem, item === avPlayer.currentItem else { return }
        playbackState = .idle
        isPresenting = false
        onStateChange?()
    }

    // MARK: - Format Routing

    private func selectBackend(container: String?, url: URL) -> PlayerBackend {
        if let container {
            let lower = container.lowercased()

            // WHEP screen mirroring
            if lower == "application/x-whep" {
                return .webrtc
            }

            // Images
            if lower.hasPrefix("image/") {
                return .image
            }

            // HLS is better on AVPlayer
            if lower == "application/x-mpegurl" || lower == "application/vnd.apple.mpegurl" {
                return .avPlayer
            }

            // Native AVPlayer formats
            if lower == "video/mp4" || lower == "video/quicktime" || lower.hasPrefix("audio/") {
                return .avPlayer
            }

            // Everything else (MKV, WebM, AVI, TS, etc.) goes to VLC
            return .vlc
        }

        // No MIME — check file extension
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "m3u8":
            return .avPlayer
        case "mp4", "mov", "m4v", "m4a", "mp3", "aac", "wav":
            return .avPlayer
        case "jpg", "jpeg", "png", "gif", "bmp", "webp", "heic":
            return .image
        default:
            // MKV, WebM, AVI, TS, etc.
            return .vlc
        }
    }

    // MARK: - Playback Commands

    func play(message: PlayMessage) {
        guard let url = URL(string: message.url) else {
            let msg = "Invalid URL"
            lastError = msg
            onPlaybackError?(msg)
            return
        }

        // A real cast ends any sample-fallback sequence. playSample(at:) re-arms
        // the index after this call.
        sampleFallbackIndex = nil

        // Stop any current playback first
        stopInternal()

        let backend = selectBackend(container: message.container, url: url)
        blueJayPlaybackID = message.blueJayPlaybackID
        activeBackend = backend
        if let level = message.volume, level.isFinite {
            volume = min(1, max(0, level))
        }

        switch backend {
        case .avPlayer:
            playWithAVPlayer(url: url, message: message)
        case .vlc:
            playWithVLC(url: url, message: message)
        case .image:
            playImage(url: url)
        case .webrtc:
            playWithWHEP(url: url)
        }
    }

    // MARK: - AVPlayer Backend

    private func playWithAVPlayer(url: URL, message: PlayMessage) {
        activateMovieAudio()
        let asset: AVURLAsset
        if let msgHeaders = message.headers, !msgHeaders.isEmpty {
            asset = AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": msgHeaders])
        } else {
            asset = AVURLAsset(url: url)
        }

        let item = AVPlayerItem(asset: asset)

        statusObservation = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            Task { @MainActor [weak self] in
                guard let self, self.activeBackend == .avPlayer, self.avPlayer.currentItem === item else { return }
                if item.status == .failed {
                    let msg = item.error?.localizedDescription ?? "Playback failed"
                    print("[PlayerManager] AVPlayer error: \(msg)")
                    if self.advanceSampleFallback() { return }
                    self.lastError = msg
                    self.playbackState = .idle
                    self.isPresenting = false
                    self.onPlaybackError?(msg)
                    self.onStateChange?()
                }
            }
        }

        avPlayer.replaceCurrentItem(with: item)
        transportObservation = avPlayer.observe(\.timeControlStatus, options: [.new]) { [weak self, weak item] _, _ in
            Task { @MainActor in
                guard let self, let item, self.avPlayer.currentItem === item,
                      self.playbackState != .idle, item.status == .readyToPlay else { return }
                let state: PlaybackState = self.avPlayer.timeControlStatus == .paused ? .paused : .playing
                if self.playbackState != state {
                    self.playbackState = state
                    self.onStateChange?()
                }
            }
        }

        if let startTime = message.time, let bounded = boundedSeekSeconds(startTime), bounded > 0 {
            avPlayer.seek(to: CMTime(seconds: bounded, preferredTimescale: 600))
        }
        avPlayer.volume = Float(volume)
        if let spd = message.speed { setSpeed(spd) }

        avPlayer.play()
        playbackState = .playing
        isPresenting = true
        lastError = nil
        onStateChange?()
    }

    // MARK: - VLC Backend

    private func playWithVLC(url: URL, message: PlayMessage) {
        let media = VLCMedia(url: url)

        // Pass HTTP headers via VLC media options
        if let headers = message.headers {
            if let ua = headers["User-Agent"] ?? headers["user-agent"] {
                media.addOption("--http-user-agent=\(ua)")
            }
            if let ref = headers["Referer"] ?? headers["referer"] {
                media.addOption("--http-referrer=\(ref)")
            }
        }

        let player = VLCMediaPlayer()
        player.media = media

        // Set up delegate proxy for VLC callbacks
        let proxy = VLCDelegateProxy(playerManager: self)
        player.delegate = proxy
        vlcDelegate = proxy

        vlcPlayer = player
        player.audio?.volume = Int32(volume * 100)
        player.play()

        if let startTime = message.time, let ms = vlcSeekMilliseconds(from: startTime), ms > 0 {
            // VLC seek uses milliseconds for time
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak player] in
                player?.time = VLCTime(int: ms)
            }
        }
        player.audio?.volume = Int32(volume * 100)
        if let spd = message.speed { setSpeed(spd) }

        playbackState = .playing
        isPresenting = true
        lastError = nil
        onStateChange?()
    }

    // MARK: - Image Backend

    private func playImage(url: URL) {
        imageURL = url
        playbackState = .playing
        currentTime = 0
        duration = 0
        isPresenting = true
        lastError = nil
        onStateChange?()
    }

    // MARK: - WebRTC / WHEP Backend

    private func playWithWHEP(url: URL) {
        let client = WHEPClient()
        whepClient = client
        client.volume = volume

        client.onStateChange = { [weak self, weak client] state in
            guard let self, let client, self.whepClient === client else { return }
            switch state {
            case .connected:
                self.playbackState = .playing
                self.onStateChange?()
            case .failed(let msg):
                print("[PlayerManager] WHEP error: \(msg)")
                self.lastError = msg
                self.playbackState = .idle
                self.isPresenting = false
                self.whepClient = nil
                self.onPlaybackError?(msg)
                self.onStateChange?()
            case .idle:
                self.playbackState = .idle
                self.isPresenting = false
                self.whepClient = nil
                self.onStateChange?()
            case .connecting:
                break
            }
        }

        client.connect(to: url)

        playbackState = .playing
        isPresenting = true
        lastError = nil
        onStateChange?()
    }

    // MARK: - Transport Controls

    func pause() {
        switch activeBackend {
        case .avPlayer:
            avPlayer.pause()
        case .vlc:
            vlcPlayer?.pause()
        case .image, .webrtc:
            break
        }
        playbackState = .paused
        onStateChange?()
    }

    func resume() {
        switch activeBackend {
        case .avPlayer:
            activateMovieAudio()
            avPlayer.play()
            if speed != 1 { avPlayer.rate = Float(speed) }
        case .vlc:
            vlcPlayer?.play()
        case .image, .webrtc:
            break
        }
        playbackState = .playing
        onStateChange?()
    }

    func stop() {
        stopInternal()
        onStateChange?()
    }

    private func stopInternal() {
        speed = 1
        transportObservation = nil
        caption = nil
        blueJayPlaybackID = nil
        volumeNotice = nil
        switch activeBackend {
        case .avPlayer:
            statusObservation = nil
            avPlayer.pause()
            avPlayer.replaceCurrentItem(with: nil)
        case .vlc:
            vlcPlayer?.stop()
            vlcPlayer = nil
            vlcDelegate = nil
        case .image:
            imageURL = nil
        case .webrtc:
            whepClient?.disconnect()
            whepClient = nil
        }
        playbackState = .idle
        currentTime = 0
        duration = 0
        isPresenting = false
        lastError = nil
    }

    func seek(to seconds: Double) {
        guard let bounded = boundedSeekSeconds(seconds) else { return }
        switch activeBackend {
        case .avPlayer:
            avPlayer.seek(to: CMTime(seconds: bounded, preferredTimescale: 600))
        case .vlc:
            guard let ms = vlcSeekMilliseconds(from: bounded) else { return }
            vlcPlayer?.time = VLCTime(int: ms)
        case .image, .webrtc:
            break
        }
    }

    func setVolume(_ vol: Double) {
        guard vol.isFinite else { return }
        volume = max(0, min(1, vol))
        volumeNotice = VolumeNotice(label: "OvrCast", level: volume)
        switch activeBackend {
        case .avPlayer:
            avPlayer.volume = Float(volume)
        case .vlc:
            // VLC volume is 0-200, where 100 = normal
            vlcPlayer?.audio?.volume = Int32(volume * 100)
        case .webrtc:
            whepClient?.volume = volume
        case .image:
            break
        }
    }

    func setSpeed(_ spd: Double) {
        guard spd.isFinite, (0.25...4).contains(spd) else { return }
        speed = spd
        if playbackState == .playing {
            switch activeBackend {
            case .avPlayer:
                avPlayer.rate = Float(spd)
            case .vlc:
                vlcPlayer?.rate = Float(spd)
            case .image, .webrtc:
                break
            }
        }
    }

    // MARK: - Demo

    /// Prefer the offline motion clip. Keep remote mirrors for bundle or decoding failures.
    static let sampleVideoURLs = [
        Bundle.main.url(forResource: "MotionSample", withExtension: "mp4")?.absoluteString,
        "https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4",
        "https://download.blender.org/peach/bigbuckbunny_movies/BigBuckBunny_320x180.mp4",
    ].compactMap { $0 }

    /// Index into sampleVideoURLs while a sample is playing; nil during normal casts.
    private var sampleFallbackIndex: Int?

    func playSample() {
        playSample(at: 0)
    }

    private func playSample(at index: Int) {
        play(message: PlayMessage(
            container: "video/mp4",
            url: Self.sampleVideoURLs[index]
        ))
        // Set after play(message:), which clears it for normal casts.
        sampleFallbackIndex = index
    }

    /// Returns true when a failed sample play was retried on the next mirror.
    private func advanceSampleFallback() -> Bool {
        guard let index = sampleFallbackIndex, index + 1 < Self.sampleVideoURLs.count else { return false }
        print("[PlayerManager] Sample host \(index) failed, trying mirror \(index + 1)")
        playSample(at: index + 1)
        return true
    }

    // MARK: - Playlist

    func setPlaylistItem(index: Int) {
        guard index >= 0 && index < playlist.count else {
            let msg = "Playlist index \(index) out of range (0..<\(playlist.count))"
            print("[PlayerManager] \(msg)")
            lastError = msg
            onPlaybackError?(msg)
            return
        }
        play(message: playlist[index])
    }

    // MARK: - VLC State Update (called from delegate proxy)

    func vlcStateDidChange() {
        guard activeBackend == .vlc, let vlc = vlcPlayer else { return }

        switch vlc.state {
        case .playing:
            playbackState = .playing
        case .paused:
            playbackState = .paused
        case .stopped, .ended, .error:
            if vlc.state == .error {
                let msg = "VLC playback error"
                print("[PlayerManager] \(msg)")
                lastError = msg
                onPlaybackError?(msg)
            }
            playbackState = .idle
            isPresenting = false
            vlcPlayer = nil
            vlcDelegate = nil
        default:
            break
        }
        onStateChange?()
    }

    func vlcTimeDidChange() {
        guard activeBackend == .vlc, let vlc = vlcPlayer else { return }
        let ms = vlc.time.intValue
        currentTime = Double(ms) / 1000.0

        if let media = vlc.media, media.length.intValue > 0 {
            duration = Double(media.length.intValue) / 1000.0
        }
        onStateChange?()
    }
}

// MARK: - VLC Delegate Proxy

/// Bridges VLCMediaPlayerDelegate (Obj-C) to our @MainActor PlayerManager.
class VLCDelegateProxy: NSObject, VLCMediaPlayerDelegate {

    private weak var playerManager: PlayerManager?

    init(playerManager: PlayerManager) {
        self.playerManager = playerManager
    }

    func mediaPlayerStateChanged(_ aNotification: Notification) {
        Task { @MainActor [weak self] in
            self?.playerManager?.vlcStateDidChange()
        }
    }

    func mediaPlayerTimeChanged(_ aNotification: Notification) {
        Task { @MainActor [weak self] in
            self?.playerManager?.vlcTimeDidChange()
        }
    }
}
