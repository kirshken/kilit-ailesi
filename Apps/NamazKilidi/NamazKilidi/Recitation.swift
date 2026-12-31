import AVFoundation
import KilitCore
import MediaPlayer
import SwiftUI

/// Kur'an dinleme: sureler uygulamada durmaz, dinlenirken internetten gelir; isteyen indirir.
/// Kayıtlar: Aaqib Azeez, CC0 (Wikimedia Commons).
@MainActor
final class RecitationPlayer: ObservableObject {
    @Published private(set) var surah: Int?
    @Published private(set) var isPlaying = false
    /// Ses gelene kadar beklerken.
    @Published private(set) var isWaiting = false
    @Published private(set) var time = 0.0
    @Published private(set) var duration = 0.0
    @Published private(set) var downloaded: Set<Int> = []
    @Published private(set) var downloading: Int?
    @Published var error: String?

    private static let base = URL(string: "https://github.com/kirshken/kilit-ailesi/releases/download/ses-1/")!
    nonisolated static let reciter = "Aaqib Azeez"
    /// Yarıda kalan surelerin saniyesi.
    private static let placesKey = "kilit.ses.places"

    private let player = AVPlayer()
    private let loader = RangeLoader()
    private var item: AVPlayerItem?
    private var observers: [NSKeyValueObservation] = []
    private var tokens: [NSObjectProtocol] = []
    private var hasRemote = false
    private var wantsPlay = false

    init() {
        refreshDownloads()
        observers = [
            player.observe(\.timeControlStatus) { [weak self] p, _ in
                let status = p.timeControlStatus
                Task { @MainActor in
                    self?.isPlaying = status != .paused
                    self?.isWaiting = status == .waitingToPlayAtSpecifiedRate
                    self?.publishNowPlaying()
                }
            },
        ]
        _ = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 2), queue: .main) { [weak self] now in
            MainActor.assumeIsolated { self?.tick(now.seconds) }
        }
        let center = NotificationCenter.default
        tokens = [
            center.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: nil, queue: .main) { [weak self] note in
                let ended = note.object as AnyObject?
                MainActor.assumeIsolated { if let self, ended === self.item { self.finished() } }
            },
            center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
                let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                let options = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
                MainActor.assumeIsolated {
                    guard let self, self.surah != nil else { return }
                    if type == AVAudioSession.InterruptionType.began.rawValue {
                        self.savePlace()
                    } else if self.wantsPlay, AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume) {
                        self.resume()
                    }
                }
            },
        ]
    }

    // MARK: Çalma

    func play(_ number: Int) {
        if number == surah, item?.status != .failed { return resume() }
        savePlace()
        error = nil
        surah = number
        time = 0
        duration = 0
        let asset: AVURLAsset
        if downloaded.contains(number) {
            asset = AVURLAsset(url: Self.file(number))
        } else {
            asset = AVURLAsset(url: RangeLoader.url(for: Self.remote(number)))
            asset.resourceLoader.setDelegate(loader, queue: loader.queue)
        }
        let item = AVPlayerItem(asset: asset)
        self.item = item
        observers.removeSubrange(1...)
        observers.append(item.observe(\.status) { [weak self] item, _ in
            Task { @MainActor in self?.statusChanged(of: item) }
        })
        player.replaceCurrentItem(with: item)
        let start = Self.places[String(number)] ?? 0
        if start > 0 { player.seek(to: CMTime(seconds: start, preferredTimescale: 600)) }
        connectRemote()
        resume()
    }

    func resume() {
        wantsPlay = true
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        try? AVAudioSession.sharedInstance().setActive(true)
        player.play()
    }

    func pause() {
        wantsPlay = false
        player.pause()
        savePlace()
    }

    func seek(to seconds: Double) {
        time = min(max(0, seconds), duration)
        player.seek(to: CMTime(seconds: time, preferredTimescale: 600)) { [weak self] _ in
            Task { @MainActor in self?.publishNowPlaying() }
        }
    }

    /// Çaları kapatır; kalınan yer saklanır.
    func close() {
        savePlace()
        stop()
    }

    private func stop() {
        wantsPlay = false
        player.pause()
        player.replaceCurrentItem(with: nil)
        item = nil
        surah = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func finished() {
        time = 0
        savePlace()
        stop()
    }

    private func tick(_ seconds: Double) {
        guard surah != nil, item?.status == .readyToPlay else { return }
        time = seconds
        // Uygulama kapatılırsa da yer kaybolmasın.
        if Int(seconds) % 10 == 0 { savePlace() }
    }

    private func statusChanged(of changed: AVPlayerItem) {
        guard changed === item else { return }
        if changed.status == .readyToPlay {
            let length = changed.duration.seconds
            duration = length.isFinite ? length : 0
            publishNowPlaying()
        } else if changed.status == .failed {
            stop()
            error = L("Ses açılamadı. İnternet bağlantınızı kontrol edip tekrar deneyin.")
        }
    }

    // MARK: Kalınan yer

    private static var places: [String: Double] {
        get { UserDefaults.standard.dictionary(forKey: placesKey) as? [String: Double] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: placesKey) }
    }

    private func savePlace() {
        guard let surah else { return }
        // Baştaki birkaç saniye için yer tutmaya gerek yok.
        Self.places[String(surah)] = time > 5 ? time : nil
    }

    // MARK: Kilit ekranı

    private func connectRemote() {
        guard !hasRemote else { return }
        hasRemote = true
        let remote = MPRemoteCommandCenter.shared()
        remote.playCommand.addTarget { [weak self] _ in MainActor.assumeIsolated { self?.resume() }; return .success }
        remote.pauseCommand.addTarget { [weak self] _ in MainActor.assumeIsolated { self?.pause() }; return .success }
        remote.togglePlayPauseCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { if let self { self.isPlaying ? self.pause() : self.resume() } }
            return .success
        }
        remote.skipBackwardCommand.preferredIntervals = [15]
        remote.skipForwardCommand.preferredIntervals = [15]
        remote.skipBackwardCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { if let self { self.seek(to: self.time - 15) } }
            return .success
        }
        remote.skipForwardCommand.addTarget { [weak self] _ in
            MainActor.assumeIsolated { if let self { self.seek(to: self.time + 15) } }
            return .success
        }
        remote.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let position = event.positionTime
            MainActor.assumeIsolated { self?.seek(to: position) }
            return .success
        }
    }

    private func publishNowPlaying() {
        guard let surah else { return }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: Surahs.names[surah - 1],
            MPMediaItemPropertyArtist: Self.reciter,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: time,
            MPNowPlayingInfoPropertyPlaybackRate: player.timeControlStatus == .playing ? 1.0 : 0.0,
        ]
    }

    // MARK: İndirme

    private static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("ses", isDirectory: true)
    }

    private static func name(_ surah: Int) -> String { String(format: "%03d.m4a", locale: Locale(identifier: "en_US_POSIX"), surah) }
    private static func file(_ surah: Int) -> URL { folder.appendingPathComponent(name(surah)) }
    private static func remote(_ surah: Int) -> URL { base.appendingPathComponent(name(surah)) }

    private func refreshDownloads() {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: Self.folder.path)) ?? []
        downloaded = Set(names.compactMap { Int($0.prefix(3)) })
    }

    /// İnen seslerin telefonda kapladığı yer.
    var downloadedBytes: Int64 {
        downloaded.reduce(0) { sum, surah in
            sum + Int64((try? Self.file(surah).resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
    }

    func download(_ surah: Int) async {
        guard downloading == nil else { return }
        downloading = surah
        error = nil
        defer { downloading = nil }
        do {
            let (temp, response) = try await URLSession.shared.download(from: Self.remote(surah))
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            var folder = Self.folder
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            // Yeniden indirilebilir; iCloud yedeğinde yer tutmasın.
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
            try? FileManager.default.removeItem(at: Self.file(surah))
            try FileManager.default.moveItem(at: temp, to: Self.file(surah))
            downloaded.insert(surah)
        } catch {
            self.error = L("Ses indirilemedi. İnternet bağlantınızı kontrol edip tekrar deneyin.")
        }
    }

    func remove(_ surah: Int) {
        if self.surah == surah { close() }
        try? FileManager.default.removeItem(at: Self.file(surah))
        downloaded.remove(surah)
    }

    func removeAll() {
        close()
        try? FileManager.default.removeItem(at: Self.folder)
        downloaded = []
    }

    /// "Verilerimi sil": inen sesler ve kalınan yerler.
    func erase() {
        removeAll()
        UserDefaults.standard.removeObject(forKey: Self.placesKey)
    }
}

/// Sesi sunucudan parça parça alır. GitHub dosyayı genel türle sunar ve verdiği bağlantı kısa sürede
/// geçersiz olur; AVPlayer ikisini de kaldıramaz. Burada tür belirtilir, her parça baştan istenir.
final class RangeLoader: NSObject, AVAssetResourceLoaderDelegate {
    let queue = DispatchQueue(label: "ses.parca")
    private static let scheme = "sesparca"
    private var tasks: [ObjectIdentifier: Task<Void, Never>] = [:]

    static func url(for remote: URL) -> URL {
        var parts = URLComponents(url: remote, resolvingAgainstBaseURL: false)!
        parts.scheme = scheme
        return parts.url!
    }

    func resourceLoader(_ resourceLoader: AVAssetResourceLoader,
                        shouldWaitForLoadingOfRequestedResource request: AVAssetResourceLoadingRequest) -> Bool {
        guard let url = request.request.url, url.scheme == Self.scheme,
              var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return false }
        parts.scheme = "https"
        guard let remote = parts.url else { return false }
        let id = ObjectIdentifier(request)
        tasks[id] = Task { [weak self] in
            do {
                try await Self.serve(request, from: remote)
                if !Task.isCancelled { request.finishLoading() }
            } catch {
                if !Task.isCancelled { request.finishLoading(with: error) }
            }
            self?.queue.async { self?.tasks[id] = nil }
        }
        return true
    }

    func resourceLoader(_ resourceLoader: AVAssetResourceLoader, didCancel request: AVAssetResourceLoadingRequest) {
        tasks.removeValue(forKey: ObjectIdentifier(request))?.cancel()
    }

    private static func serve(_ request: AVAssetResourceLoadingRequest, from url: URL) async throws {
        var offset = request.dataRequest?.requestedOffset ?? 0
        var end = request.dataRequest.map { $0.requestedOffset + Int64($0.requestedLength) } ?? 2
        // İlk parça küçük: ses çabuk başlasın.
        var size: Int64 = 128 * 1024
        while offset < end {
            try Task.checkCancellation()
            let (data, total) = try await chunk(url, offset..<min(end, offset + size))
            if let info = request.contentInformationRequest {
                info.contentType = AVFileType.m4a.rawValue
                info.contentLength = total
                info.isByteRangeAccessSupported = true
            }
            guard !data.isEmpty else { return }
            request.dataRequest?.respond(with: data)
            offset += Int64(data.count)
            end = min(end, total)
            size = 1024 * 1024
        }
    }

    /// Kısa kopmalarda birkaç kez yeniden dener.
    private static func chunk(_ url: URL, _ range: Range<Int64>) async throws -> (Data, Int64) {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        request.setValue("bytes=\(range.lowerBound)-\(range.upperBound - 1)", forHTTPHeaderField: "Range")
        for attempt in 1... {
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                guard let http = response as? HTTPURLResponse, http.statusCode == 206,
                      let total = http.value(forHTTPHeaderField: "Content-Range")?.split(separator: "/").last.flatMap({ Int64($0) }) else {
                    throw URLError(.badServerResponse)
                }
                return (data, total)
            } catch {
                if attempt == 4 || Task.isCancelled { throw error }
                try await Task.sleep(nanoseconds: UInt64(attempt) * 1_500_000_000)
            }
        }
        throw URLError(.unknown)
    }
}
