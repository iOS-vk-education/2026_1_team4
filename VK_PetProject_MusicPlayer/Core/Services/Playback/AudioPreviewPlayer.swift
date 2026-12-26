import AVFoundation
import Dispatch
import Observation

@MainActor
protocol AudioPreviewPlaying: AnyObject {
    var playingTrackID: Track.ID? { get }
    var activeTrackID: Track.ID? { get }
    var isPlaying: Bool { get }
    var currentTime: TimeInterval { get }
    var duration: TimeInterval { get }
    func togglePreview(trackID: Track.ID, url: URL) async
    func togglePlayback() async
    func seek(to time: TimeInterval) async
    func stop()
}

/// Аудио-бэкенд, методы которого вызываются только из `AudioPlayerEngine`.
nonisolated protocol PreviewAudio: AnyObject {
    var isPlaying: Bool { get }
    var currentTime: TimeInterval { get set }
    var duration: TimeInterval { get }
    func play() -> Bool
    func pause()
    func stop()
}

extension AVAudioPlayer: PreviewAudio {}

/// Снимок состояния аппаратного плеера, безопасно передаваемый на главный актор.
nonisolated struct AudioPlaybackSnapshot: Sendable, Equatable {
    let isPlaying: Bool
    let currentTime: TimeInterval
    let duration: TimeInterval
}

/// Настройка и активация системной аудиосессии вне главного потока:
/// синхронные вызовы AVAudioSession могут блокировать UI.
private nonisolated enum SystemAudioSession {
    static func activateForPlayback() async throws {
        try await Task.detached(priority: .userInitiated) {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, options: [.mixWithOthers])
            _ = try await session.activate(options: [])
        }.value
    }
}

/// Весь доступ к AVAudioPlayer идёт через этот актор на отдельной последовательной очереди.
/// `play()` и `stop()` синхронно запускают и освобождают аудиооборудование, поэтому
/// на главном потоке они приводят к предупреждению AVAudioSession Hang Risk.
actor AudioPlayerEngine {
    private let executor = DispatchSerialQueue(label: "com.pulse.audio-preview.hardware")
    nonisolated var unownedExecutor: UnownedSerialExecutor { executor.asUnownedSerialExecutor() }

    private let makeAudio: @Sendable (URL) throws -> any PreviewAudio
    private var audio: (any PreviewAudio)?
    private var currentToken: UUID?

    init(makeAudio: @escaping @Sendable (URL) throws -> any PreviewAudio) {
        self.makeAudio = makeAudio
    }

    /// Останавливает предыдущий плеер, создаёт новый и запускает воспроизведение.
    func start(url: URL, token: UUID) throws -> AudioPlaybackSnapshot {
        audio?.stop()
        audio = nil
        currentToken = token
        let created = try makeAudio(url)
        audio = created
        if !created.play() {
            audio = nil
            currentToken = nil
        }
        return Self.snapshot(for: created)
    }

    func play(token: UUID) -> Bool {
        guard token == currentToken, let audio else { return false }
        return audio.play()
    }

    func pause(token: UUID) -> AudioPlaybackSnapshot? {
        guard token == currentToken, let audio else { return nil }
        audio.pause()
        return Self.snapshot(for: audio)
    }

    func seek(to time: TimeInterval, token: UUID) -> TimeInterval? {
        guard token == currentToken, let audio else { return nil }
        let length = Self.validDuration(audio.duration)
        let target = Self.clamped(time, upperBound: length)
        audio.currentTime = target
        return Self.clamped(audio.currentTime, upperBound: length)
    }

    func snapshot(token: UUID) -> AudioPlaybackSnapshot? {
        guard token == currentToken, let audio else { return nil }
        return Self.snapshot(for: audio)
    }

    /// Останавливает только тот плеер, для которого выдавался токен:
    /// устаревшая команда остановки не может прервать уже начатый новый трек.
    func stop(token: UUID) {
        guard token == currentToken else { return }
        audio?.stop()
        audio = nil
        currentToken = nil
    }

    private static func snapshot(for audio: any PreviewAudio) -> AudioPlaybackSnapshot {
        let duration = validDuration(audio.duration)
        return AudioPlaybackSnapshot(
            isPlaying: audio.isPlaying,
            currentTime: clamped(audio.currentTime, upperBound: duration),
            duration: duration
        )
    }

    private static func validDuration(_ value: TimeInterval) -> TimeInterval {
        value.isFinite && value > 0 ? value : 0
    }

    private static func clamped(_ value: TimeInterval, upperBound: TimeInterval) -> TimeInterval {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), max(upperBound, 0))
    }
}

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

    @ObservationIgnored private let engine: AudioPlayerEngine
    @ObservationIgnored private let activateAudioSession: () async throws -> Void
    @ObservationIgnored private let progressInterval: TimeInterval
    @ObservationIgnored private var activeToken: UUID?
    @ObservationIgnored private var activeURL: URL?
    @ObservationIgnored private var sessionIsActive = false
    @ObservationIgnored private var progressTask: Task<Void, Never>?
    @ObservationIgnored private var playbackGeneration = 0
    @ObservationIgnored private var pendingStopTask: Task<Void, Never>?

    convenience init() {
        self.init(
            activateAudioSession: {
                try await SystemAudioSession.activateForPlayback()
            },
            makeAudio: { url in
                try AVAudioPlayer(contentsOf: url)
            }
        )
    }

    init(
        progressInterval: TimeInterval = Constants.progressInterval,
        activateAudioSession: @escaping () async throws -> Void = {},
        makeAudio: @escaping @Sendable (URL) throws -> any PreviewAudio
    ) {
        self.progressInterval = progressInterval
        self.activateAudioSession = activateAudioSession
        self.engine = AudioPlayerEngine(makeAudio: makeAudio)
    }

    deinit {
        progressTask?.cancel()
    }

    /// Нажатие на строку: другой трек запускается с начала, тот же — ставится на паузу или продолжается.
    func togglePreview(trackID: Track.ID, url: URL) async {
        guard url.isFileURL, FileManager.default.isReadableFile(atPath: url.path) else {
            stop()
            return
        }

        if activeTrackID == trackID, activeURL == url {
            await toggleCurrentPlayback()
            return
        }

        stop()
        let generation = playbackGeneration
        let token = UUID()
        activeToken = token
        activeURL = url
        do {
            try await ensureAudioSessionActive()
            guard generation == playbackGeneration, !Task.isCancelled else { return }
            let snapshot = try await engine.start(url: url, token: token)
            guard generation == playbackGeneration else { return }
            guard !Task.isCancelled, snapshot.isPlaying else {
                stop()
                return
            }
            activeTrackID = trackID
            isPlaying = true
            duration = snapshot.duration
            currentTime = snapshot.currentTime
            startProgressTimer()
        } catch {
            // Ошибка активации сессии или чтения файла оставляет плеер остановленным.
            // Не трогаем состояние, если за время await уже начали другой трек.
            if generation == playbackGeneration {
                stop()
            }
        }
    }

    /// Явная кнопка play/pause в раскрытой строке.
    func togglePlayback() async {
        guard activeToken != nil else { return }
        await toggleCurrentPlayback()
    }

    /// Перематывает активный трек, не меняя состояние play/pause.
    func seek(to time: TimeInterval) async {
        guard let token = activeToken else { return }
        let generation = playbackGeneration
        let target = Self.clamped(time, upperBound: duration)
        let actual = await engine.seek(to: target, token: token)
        guard generation == playbackGeneration, let actual else { return }
        currentTime = Self.clamped(actual, upperBound: duration)
    }

    /// Синхронно сбрасывает состояние для UI; остановка аудиооборудования уходит в actor.
    func stop() {
        playbackGeneration &+= 1
        stopProgressTimer()
        let token = activeToken
        activeToken = nil
        activeURL = nil
        activeTrackID = nil
        isPlaying = false
        currentTime = 0
        duration = 0
        guard let token else { return }
        pendingStopTask = Task { [engine] in
            await engine.stop(token: token)
        }
    }

    /// Ждёт завершения фоновой остановки. Нужен тестам и не используется в UI.
    func waitForPendingStop() async {
        await pendingStopTask?.value
    }

    /// Забирает актуальную позицию у аудиоплеера. Вызывается циклом прогресса и в тестах.
    func refreshProgress() async {
        guard isPlaying, let token = activeToken else { return }
        let generation = playbackGeneration
        guard let snapshot = await engine.snapshot(token: token) else { return }
        guard generation == playbackGeneration, isPlaying else { return }
        if !snapshot.isPlaying {
            // Трек закончился: строка остаётся раскрытой, но готова к повторному запуску с нуля.
            isPlaying = false
            currentTime = 0
            stopProgressTimer()
            return
        }
        let length = snapshot.duration
        if length > 0 {
            duration = length
        }
        currentTime = Self.clamped(snapshot.currentTime, upperBound: duration)
    }

    // MARK: - Private

    private func ensureAudioSessionActive() async throws {
        guard !sessionIsActive else { return }
        try await activateAudioSession()
        sessionIsActive = true
    }

    private func toggleCurrentPlayback() async {
        guard let token = activeToken else { return }
        let generation = playbackGeneration
        if isPlaying {
            let snapshot = await engine.pause(token: token)
            guard generation == playbackGeneration else { return }
            isPlaying = false
            if let snapshot {
                currentTime = Self.clamped(snapshot.currentTime, upperBound: duration)
            }
            stopProgressTimer()
            return
        }

        // После окончания AVAudioPlayer нужно явно вернуть на начало перед повтором.
        if duration > 0, currentTime >= duration - Constants.restartTolerance {
            let actual = await engine.seek(to: 0, token: token)
            guard generation == playbackGeneration else { return }
            currentTime = actual ?? 0
        }
        let started = await engine.play(token: token)
        guard generation == playbackGeneration else { return }
        if started {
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
                await self.refreshProgress()
            }
        }
    }

    private func stopProgressTimer() {
        progressTask?.cancel()
        progressTask = nil
    }

    private static func clamped(_ value: TimeInterval, upperBound: TimeInterval) -> TimeInterval {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), max(upperBound, 0))
    }
}
