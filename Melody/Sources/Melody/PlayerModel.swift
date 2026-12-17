import Foundation
import AVFoundation
import AppKit
import MediaPlayer
import UniformTypeIdentifiers

struct Track: Identifiable, Equatable {
    let id = UUID()
    let url: URL
    var title: String
    var artist: String
    var duration: Double
    var artwork: NSImage?
    /// Seed sinh gradient ngẫu nhiên, đổi mỗi khi bài được chuyển tới
    var paletteSeed = UInt64.random(in: .min ... .max)

    static func == (lhs: Track, rhs: Track) -> Bool { lhs.id == rhs.id }
}

enum RepeatMode { case off, all, one }

@MainActor
final class PlayerModel: NSObject, ObservableObject, AVAudioPlayerDelegate {
    static let shared = PlayerModel()

    @Published var tracks: [Track] = []
    @Published var currentIndex: Int? = nil
    @Published var isPlaying = false
    @Published var currentTime: Double = 0
    @Published var volume: Float = 0.8 {
        didSet {
            player?.volume = volume
            UserDefaults.standard.set(volume, forKey: "volume")
        }
    }
    @Published var shuffle = false
    @Published var repeatMode: RepeatMode = .off

    /// Bài đang được tải từ Google Drive về để phát
    @Published private(set) var downloadingID: UUID?
    /// Bài tải không được (mất mạng, Google Drive chưa chạy…)
    @Published private(set) var failedID: UUID?
    /// Đang dò danh sách bài trong thư mục Google Drive
    @Published private(set) var scanningCloud = false
    private var download: CloudDownload?

    private var player: AVAudioPlayer?
    private var timer: Timer?
    private var lastVolume: Float = 0.8

    nonisolated static let audioExtensions: Set<String> = ["mp3", "m4a", "aac", "wav", "aiff", "aif", "flac", "alac", "caf", "m4b"]

    override init() {
        super.init()
        if UserDefaults.standard.object(forKey: "volume") != nil {
            volume = UserDefaults.standard.float(forKey: "volume")
        }
        let saved = UserDefaults.standard.stringArray(forKey: "playlist") ?? []
        let urls = saved.map { URL(fileURLWithPath: $0) }
            // Bài trên Drive luôn được giữ lại, kể cả khi app Google Drive chưa chạy
            .filter { CloudDrive.isCloud($0) || FileManager.default.fileExists(atPath: $0.path) }
        append(urls)
        setupRemoteCommands()
    }

    // MARK: - Thông tin hiện tại

    var currentTrack: Track? {
        guard let i = currentIndex, tracks.indices.contains(i) else { return nil }
        return tracks[i]
    }

    var duration: Double {
        if let p = player { return p.duration }
        return currentTrack?.duration ?? 0
    }

    // MARK: - Thêm / xoá nhạc

    func openPanel() {
        let panel = NSOpenPanel()
        panel.title = "Chọn Bài Hát Hoặc Thư Mục Nhạc"
        panel.prompt = "Thêm"
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.audio]
        if panel.runModal() == .OK {
            addURLs(panel.urls)
        }
    }

    /// Chọn nhạc trong Google Drive
    func openGoogleDrive() {
        guard let app = CloudDrive.appURL else {
            let alert = NSAlert()
            alert.messageText = "Chưa Có Google Drive"
            alert.informativeText = "Bạn cần cài app Google Drive cho máy tính và đăng nhập, rồi bấm lại nút này."
            alert.addButton(withTitle: "Mở Trang Tải")
            alert.addButton(withTitle: "Để Sau").keyEquivalent = "\u{1b}"   // phím Esc
            if alert.runModal() == .alertFirstButtonReturn { NSWorkspace.shared.open(CloudDrive.downloadPage) }
            return
        }
        if NSRunningApplication.runningApplications(withBundleIdentifier: CloudDrive.appID).isEmpty {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = false
            NSWorkspace.shared.openApplication(at: app, configuration: config)
        }
        let panel = NSOpenPanel()
        panel.title = "Chọn Nhạc Trong Google Drive"
        panel.message = "Chọn Bài Hát Hoặc Thư Mục Nhạc Trong Google Drive"
        panel.prompt = "Thêm"
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.audio]
        panel.directoryURL = CloudDrive.startFolder
        if panel.runModal() == .OK { addURLs(panel.urls) }
    }

    func addURLs(_ urls: [URL]) {
        guard urls.contains(where: CloudDrive.isCloud) else {
            append(Self.audioFiles(in: urls))
            return
        }
        // Thư mục trên mạng có thể liệt kê chậm, nên làm ở luồng phụ để app không bị đơ
        scanningCloud = true
        Task {
            let files = await Task.detached { Self.audioFiles(in: urls) }.value
            scanningCloud = false
            append(files)
            if files.isEmpty {
                let alert = NSAlert()
                alert.messageText = "Không Thấy Bài Hát Nào"
                alert.informativeText = "Thư mục này không có file nhạc, hoặc Google Drive chưa đăng nhập hay chưa có mạng."
                alert.runModal()
            }
        }
    }

    /// Lấy mọi file nhạc trong các mục được chọn (kể cả thư mục con), xếp theo tên
    nonisolated private static func audioFiles(in urls: [URL]) -> [URL] {
        var files: [URL] = []
        let fm = FileManager.default
        for url in urls {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { continue }
            if isDir.boolValue {
                if let en = fm.enumerator(at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
                    for case let f as URL in en where audioExtensions.contains(f.pathExtension.lowercased()) {
                        files.append(f)
                    }
                }
            } else if audioExtensions.contains(url.pathExtension.lowercased()) {
                files.append(url)
            }
        }
        return files.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    private func append(_ files: [URL]) {
        var existing = Set(tracks.map { $0.url.standardizedFileURL })
        for f in files {
            let key = f.standardizedFileURL
            if existing.contains(key) { continue }
            existing.insert(key)
            // Không mở file chưa tải, nếu không cả thư mục sẽ bị tải về cùng lúc
            let onlyOnline = CloudDrive.needsDownload(f)
            let t = Track(url: f,
                          title: f.deletingPathExtension().lastPathComponent,
                          artist: "Không Rõ Nghệ Sĩ",
                          duration: onlyOnline ? 0 : Self.quickDuration(f),
                          artwork: nil)
            tracks.append(t)
            let id = t.id
            if !onlyOnline { Task { await self.loadMetadata(for: id, url: f) } }
        }
        save()
    }

    func remove(_ track: Track) {
        guard let i = tracks.firstIndex(of: track) else { return }
        let wasCurrent = (i == currentIndex)
        tracks.remove(at: i)
        if wasCurrent {
            stop()
        } else if let c = currentIndex, i < c {
            currentIndex = c - 1
        }
        save()
    }

    func clearAll() {
        stop()
        tracks.removeAll()
        save()
    }

    private func save() {
        UserDefaults.standard.set(tracks.map { $0.url.path }, forKey: "playlist")
    }

    private static func quickDuration(_ url: URL) -> Double {
        guard let p = try? AVAudioPlayer(contentsOf: url) else { return 0 }
        let d: Double = p.duration
        return d.isFinite ? d : 0
    }

    private func loadMetadata(for id: UUID, url: URL) async {
        let asset = AVURLAsset(url: url)
        let dur: CMTime? = try? await asset.load(.duration)
        let meta: [AVMetadataItem] = (try? await asset.load(.commonMetadata)) ?? []
        var title: String?
        var artist: String?
        var art: NSImage?
        for item in meta {
            guard let key = item.commonKey else { continue }
            switch key {
            case .commonKeyTitle:
                title = try? await item.load(.stringValue)
            case .commonKeyArtist:
                artist = try? await item.load(.stringValue)
            case .commonKeyArtwork:
                if let data = try? await item.load(.dataValue) {
                    art = NSImage(data: data)
                }
            default:
                break
            }
        }
        guard let i = tracks.firstIndex(where: { $0.id == id }) else { return }
        if let title, !title.isEmpty { tracks[i].title = title }
        if let artist, !artist.isEmpty { tracks[i].artist = artist }
        if let art { tracks[i].artwork = art }
        if let d = dur {
            let seconds: Double = d.seconds
            if seconds.isFinite, seconds > 0 { tracks[i].duration = seconds }
        }
        if i == currentIndex { updateNowPlaying() }
    }

    // MARK: - Điều khiển phát

    func play(_ track: Track) {
        if let i = tracks.firstIndex(of: track) {
            if i == currentIndex { togglePlay() } else { play(at: i) }
        }
    }

    func play(at index: Int) {
        guard tracks.indices.contains(index) else { return }
        cancelDownload()
        failedID = nil
        if CloudDrive.needsDownload(tracks[index].url) {
            downloadThenPlay(index)
            return
        }
        do {
            let p = try AVAudioPlayer(contentsOf: tracks[index].url)
            p.delegate = self
            p.volume = volume
            p.prepareToPlay()
            player?.stop()
            player = p
            if index != currentIndex {
                tracks[index].paletteSeed = UInt64.random(in: .min ... .max)
            }
            currentIndex = index
            currentTime = 0
            p.play()
            isPlaying = true
            startTimer()
            updateNowPlaying()
        } catch {
            NSSound.beep()
        }
    }

    /// Bài còn ở trên mạng: tải về trước, xong thì tự phát
    private func downloadThenPlay(_ index: Int) {
        let track = tracks[index]
        player?.stop()
        player = nil
        timer?.invalidate()
        timer = nil
        isPlaying = false
        currentTime = 0
        if index != currentIndex { tracks[index].paletteSeed = UInt64.random(in: .min ... .max) }
        currentIndex = index
        downloadingID = track.id
        updateNowPlaying()
        let job = CloudDownload()
        download = job
        job.start(track.url) { [weak self] ok in
            // Trong lúc tải, người dùng có thể đã chuyển bài hoặc xoá bài này
            guard let self, self.download === job else { return }
            self.download = nil
            self.downloadingID = nil
            guard let i = self.tracks.firstIndex(of: track) else { return }
            if ok, !CloudDrive.needsDownload(track.url) {
                self.play(at: i)
                Task { await self.loadMetadata(for: track.id, url: track.url) }
            } else {
                self.failedID = track.id
            }
        }
    }

    private func cancelDownload() {
        download?.cancel()
        download = nil
        downloadingID = nil
    }

    func togglePlay() {
        if downloadingID != nil {   // đang tải mà bấm nữa thì huỷ
            cancelDownload()
            return
        }
        guard let p = player else {
            if !tracks.isEmpty { play(at: shuffle ? randomIndex() : (currentIndex ?? 0)) }
            return
        }
        if p.isPlaying {
            p.pause()
            isPlaying = false
        } else {
            p.play()
            isPlaying = true
        }
        updateNowPlaying()
    }

    func stop() {
        cancelDownload()
        player?.stop()
        player = nil
        isPlaying = false
        currentIndex = nil
        currentTime = 0
        timer?.invalidate()
        timer = nil
        updateNowPlaying()
    }

    func next() {
        guard !tracks.isEmpty else { return }
        if shuffle {
            play(at: randomIndex())
        } else {
            let n = (currentIndex ?? -1) + 1
            play(at: n < tracks.count ? n : 0)
        }
    }

    func previous() {
        guard !tracks.isEmpty else { return }
        if currentTime > 3, let c = currentIndex {
            play(at: c)
            return
        }
        let p = (currentIndex ?? 0) - 1
        play(at: p >= 0 ? p : tracks.count - 1)
    }

    func seek(to time: Double) {
        guard let p = player else { return }
        p.currentTime = max(0, min(time, p.duration))
        currentTime = p.currentTime
        updateNowPlaying()
    }

    func cycleRepeat() {
        switch repeatMode {
        case .off: repeatMode = .all
        case .all: repeatMode = .one
        case .one: repeatMode = .off
        }
    }

    func toggleMute() {
        if volume > 0 {
            lastVolume = volume
            volume = 0
        } else {
            volume = lastVolume > 0 ? lastVolume : 0.8
        }
    }

    private func randomIndex() -> Int {
        guard tracks.count > 1 else { return 0 }
        var r = Int.random(in: 0..<tracks.count)
        while r == currentIndex { r = Int.random(in: 0..<tracks.count) }
        return r
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let s = self else { return }
            Task { @MainActor in s.tick() }
        }
    }

    private func tick() {
        currentTime = player?.currentTime ?? 0
    }

    private func trackFinished() {
        switch repeatMode {
        case .one:
            play(at: currentIndex ?? 0)
        default:
            if shuffle {
                play(at: randomIndex())
            } else if let c = currentIndex, c + 1 < tracks.count {
                play(at: c + 1)
            } else if repeatMode == .all, !tracks.isEmpty {
                play(at: 0)
            } else {
                isPlaying = false
                player?.currentTime = 0
                currentTime = 0
                updateNowPlaying()
            }
        }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.trackFinished() }
    }

    // MARK: - Phím media (F7/F8/F9) & Trung tâm điều khiển

    private func setupRemoteCommands() {
        let c = MPRemoteCommandCenter.shared()
        c.togglePlayPauseCommand.addTarget { [weak self] _ in
            guard let s = self else { return .commandFailed }
            Task { @MainActor in s.togglePlay() }
            return .success
        }
        c.playCommand.addTarget { [weak self] _ in
            guard let s = self else { return .commandFailed }
            Task { @MainActor in if !s.isPlaying { s.togglePlay() } }
            return .success
        }
        c.pauseCommand.addTarget { [weak self] _ in
            guard let s = self else { return .commandFailed }
            Task { @MainActor in if s.isPlaying { s.togglePlay() } }
            return .success
        }
        c.nextTrackCommand.addTarget { [weak self] _ in
            guard let s = self else { return .commandFailed }
            Task { @MainActor in s.next() }
            return .success
        }
        c.previousTrackCommand.addTarget { [weak self] _ in
            guard let s = self else { return .commandFailed }
            Task { @MainActor in s.previous() }
            return .success
        }
        c.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let s = self, let e = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let pos = e.positionTime
            Task { @MainActor in s.seek(to: pos) }
            return .success
        }
    }

    private func updateNowPlaying() {
        let center = MPNowPlayingInfoCenter.default()
        guard let t = currentTrack else {
            center.nowPlayingInfo = nil
            center.playbackState = .stopped
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: t.title,
            MPMediaItemPropertyArtist: t.artist,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
        if let img = t.artwork {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: img.size) { _ in img }
        }
        center.nowPlayingInfo = info
        center.playbackState = isPlaying ? .playing : .paused
    }
}
