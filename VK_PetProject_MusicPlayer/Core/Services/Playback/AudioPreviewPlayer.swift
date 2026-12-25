import AVFoundation
import Observation

@MainActor
protocol AudioPreviewPlaying: AnyObject {
    var playingTrackID: Track.ID? { get }
    var activeTrackID: Track.ID? { get }
    var isPlaying: Bool { get }
    var currentTime: TimeInterval { get }
    var duration: TimeInterval { get }
    func togglePreview(trackID: Track.ID, url: URL)
    func togglePlayback()
    func seek(to time: TimeInterval)
    func stop()
}

@MainActor
protocol PreviewAudio: AnyObject {
    var isPlaying: Bool { get }
    var currentTime: TimeInterval { get set }
    var duration: TimeInterval { get }
    func play() -> Bool
    func pause()
    func stop()
}

extension AVAudioPlayer: PreviewAudio {}

/// Проигрывает выбранный трек библиотеки и публикует состояние для inline-плеера.
@MainActor
@Observable
final class AudioPreviewPlayer: AudioPreviewPlaying {
    private enum Constants {
        /// 20 обновлений в секунду: ползунок движется плавно, без лишней нагрузки.
        static let progressInterval: TimeInterval = 0.05
        /// Если пауза осталась у самого конца, повторный запуск начинается с нуля.
        static let restartTolerance: TimeInterval = 0.1
    }

    /// Трек, строка которого раскрыта: играет или стоит на паузе.
    private(set) var activeTrackID: Track.ID?
    private(set) var isPlaying = false
    private(set) var currentTime: TimeInterval = 0
    private(set) var duration: TimeInterval = 0

    var playingTrackID: Track.ID? {
        isPlaying ? activeTrackID : nil
    }

    @ObservationIgnored private let makeAudio: (URL) throws -> any PreviewAudio
    @ObservationIgnored private let progressInterval: TimeInterval
    @ObservationIgnored private var current: (id: Track.ID, url: URL, audio: any PreviewAudio)?
    @ObservationIgnored private var progressTask: Task<Void, Never>?

    convenience init() {
        var configured = false
        self.init { url in
            let audio = try AVAudioPlayer(contentsOf: url)
            if !configured {
                try AVAudioSession.sharedInstance().setCategory(.playback, options: .mixWithOthers)
                configured = true
            }
            return audio
        }
    }

    init(
        progressInterval: TimeInterval = Constants.progressInterval,
        makeAudio: @escaping (URL) throws -> any PreviewAudio
    ) {
        self.progressInterval = progressInterval
        self.makeAudio = makeAudio
    }

    deinit {
        progressTask?.cancel()
    }

    /// Нажатие на строку: другой трек запускается с начала, тот же — ставится на паузу или продолжается.
    func togglePreview(trackID: Track.ID, url: URL) {
        guard url.isFileURL, FileManager.default.isReadableFile(atPath: url.path) else {
            stop()
            return
        }

        if let current, current.id == trackID, current.url == url {
            toggleCurrentPlayback()
            return
        }

        stop()
        do {
            let audio = try makeAudio(url)
            if audio.play() {
                current = (id: trackID, url: url, audio: audio)
                activeTrackID = trackID
                isPlaying = true
                duration = Self.validDuration(audio.duration)
                currentTime = Self.clamped(audio.currentTime, upperBound: duration)
                startProgressTimer()
            }
        } catch {
            // A missing or unreadable recording leaves the preview stopped.
            stop()
        }
    }

    /// Явная кнопка play/pause в раскрытой строке.
    func togglePlayback() {
        guard current != nil else { return }
        toggleCurrentPlayback()
    }

    /// Перематывает активный трек, не меняя состояние play/pause.
    func seek(to time: TimeInterval) {
        guard let current else { return }
        let length = duration > 0 ? duration : Self.validDuration(current.audio.duration)
        let target = Self.clamped(time, upperBound: length)
        current.audio.currentTime = target
        currentTime = target
    }

    func stop() {
        stopProgressTimer()
        current?.audio.stop()
        current = nil
        activeTrackID = nil
        isPlaying = false
        currentTime = 0
        duration = 0
    }

    /// Забирает актуальную позицию у аудиоплеера. Вызывается таймером и в тестах.
    func refreshProgress() {
        guard let current, isPlaying else { return }
        let audio = current.audio
        guard audio.isPlaying else {
            // Трек закончился: строка остаётся раскрытой, но готова к повторному запуску с нуля.
            isPlaying = false
            currentTime = 0
            stopProgressTimer()
            return
        }

        let length = Self.validDuration(audio.duration)
        if length > 0 {
            duration = length
        }
        currentTime = Self.clamped(audio.currentTime, upperBound: duration)
    }

    // MARK: - Private

    private func toggleCurrentPlayback() {
        guard let current else { return }
        if current.audio.isPlaying {
            current.audio.pause()
            isPlaying = false
            currentTime = Self.clamped(current.audio.currentTime, upperBound: duration)
            stopProgressTimer()
            return
        }

        // После окончания AVAudioPlayer нужно явно вернуть на начало перед повтором.
        if duration > 0, currentTime >= duration - Constants.restartTolerance {
            current.audio.currentTime = 0
            currentTime = 0
        }
        if current.audio.play() {
            isPlaying = true
            startProgressTimer()
        } else {
            stop()
        }
    }

    private func startProgressTimer() {
        stopProgressTimer()
        let interval = progressInterval
        progressTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(interval))
                } catch {
                    return
                }
                guard !Task.isCancelled, let self else { return }
                self.refreshProgress()
            }
        }
    }

    private func stopProgressTimer() {
        progressTask?.cancel()
        progressTask = nil
    }

    private static func validDuration(_ value: TimeInterval) -> TimeInterval {
        value.isFinite && value > 0 ? value : 0
    }

    private static func clamped(_ value: TimeInterval, upperBound: TimeInterval) -> TimeInterval {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), max(upperBound, 0))
    }
}
