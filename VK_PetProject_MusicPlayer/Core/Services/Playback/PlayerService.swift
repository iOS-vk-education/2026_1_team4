//
//  PlayerService.swift
//  VK_PetProject_MusicPlayer
//
//  Реальное воспроизведение треков библиотеки: AVAudioPlayer на локальных файлах,
//  таймер тикает позицией для обновления UI (как в PlayerServiceMock, но со звуком).
//

import Foundation
import AVFoundation
import Combine

@MainActor
final class PlayerService: PlayerServiceProtocol {
    @Published private(set) var state: PlaybackState?
    var statePublisher: AnyPublisher<PlaybackState?, Never> { $state.eraseToAnyPublisher() }

    private let libraryService: any TrackLibraryServiceProtocol
    private var player: AVAudioPlayer?
    // Timer не Sendable, а deinit у @MainActor-класса nonisolated;
    // доступ только из основного рантайма, поэтому unsafe-аннотация безопасна.
    nonisolated(unsafe) private var tickerTimer: Timer?
    // Очередь для команд AVAudioPlayer, которые блокируют вызывающий поток.
    private let audioQueue = DispatchQueue(label: "PlayerService.audio")

    init(libraryService: any TrackLibraryServiceProtocol) {
        self.libraryService = libraryService
        configureAudioSession()
    }

    /// Живая позиция из AVAudioPlayer — не зависит от частоты тиков.
    var currentTime: TimeInterval {
        player?.currentTime ?? state?.currentTime ?? 0
    }

    private func configureAudioSession() {
        // Синхронные setCategory/setActive блокируют главный поток (предупреждение SDK);
        // настраиваем сессию вне главного потока. Категория .playback — без неё звук
        // глохнет при переключателе беззвучного режима.
        Task.detached {
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.playback, mode: .default)
            try? session.setActive(true)
        }
    }

    func load(track: Track) {
        stopTicking()
        let url = libraryService.fileURL(for: track.id)
        // prepareToPlay не нужен: AVAudioPlayer готовит файл лениво при play(),
        // а вызов с главного потока даёт SDK-предупреждение о блокировке UI.
        player = url.flatMap { try? AVAudioPlayer(contentsOf: $0) }
        state = PlaybackState(
            track: track,
            isPlaying: false,
            currentTime: 0,
            duration: player?.duration ?? track.duration
        )
    }

    func play() {
        guard var current = state, !current.isPlaying else { return }
        // play() активирует аудиосессию и может блокировать поток (SDK-предупреждение
        // про UI unresponsiveness) — отправляем его на фоновую очередь.
        // Состояние по-прежнему меняется только на главном акторе.
        if let player {
            let box = UncheckedSendable(value: player)
            audioQueue.async { box.value.play() }
        }
        current.isPlaying = true
        state = current
        startTicking()
    }

    func pause() {
        stopTicking()
        guard var current = state else { return }
        player?.pause()
        current.isPlaying = false
        state = current
    }

    func seek(to time: TimeInterval) {
        guard var current = state else { return }
        let clamped = min(max(0, time), current.duration)
        player?.currentTime = clamped
        current.currentTime = clamped
        state = current
    }

    func stop() {
        pause()
        seek(to: 0)
    }

    deinit { tickerTimer?.invalidate() }

    private func startTicking() {
        stopTicking()
        // Timer в .common режиме основного рантайма: время берётся у AVAudioPlayer
        // каждые 0.5 с и не пропадает во время скролла и жестов.
        let timer = Timer(timeInterval: Constants.tickSeconds, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.tick()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        tickerTimer = timer
    }

    private func stopTicking() {
        tickerTimer?.invalidate()
        tickerTimer = nil
    }

    private func tick() {
        guard var current = state, current.isPlaying, let player else { return }
        let elapsed = player.currentTime
        let length = player.duration.isFinite ? player.duration : current.duration
        if elapsed >= length {
            player.pause()
            current.currentTime = length
            current.isPlaying = false
            stopTicking()
        } else {
            current.currentTime = elapsed
        }
        state = current
    }

    private enum Constants {
        static let tickSeconds: TimeInterval = 0.5
    }
}

/// AVAudioPlayer не Sendable, но его команды безопасны с любой очереди.
private struct UncheckedSendable<Value>: @unchecked Sendable {
    let value: Value
}