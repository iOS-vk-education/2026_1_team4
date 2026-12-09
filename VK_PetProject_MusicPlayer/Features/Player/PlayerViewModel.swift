//
//  PlayerViewModel.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 04.12.2026.
//

import Foundation
import Combine
import SwiftUI

@MainActor
final class PlayerViewModel: ObservableObject, PlayerViewModelProtocol {
    @Published private(set) var isPlaying = false
    @Published private(set) var currentTime: TimeInterval = 0
    @Published private(set) var duration: TimeInterval = 0
    @Published private(set) var scrubProgress: Double?

    var title: String { track.title }
    var artist: String { track.artist }
    var artworkColor: Color { track.artworkColor }

    var progress: Double {
        if let scrubProgress { return scrubProgress }
        return duration > 0 ? currentTime / duration : 0
    }

    var currentTimeText: String {
        (scrubProgress.map { $0 * duration } ?? currentTime).formattedTimecode()
    }

    var durationText: String { duration.formattedTimecode() }

    private let track: Track
    private let playerService: any PlayerServiceProtocol
    private var cancellables = Set<AnyCancellable>()
    private var hasStarted = false

    init(track: Track, playerService: any PlayerServiceProtocol) {
        self.track = track
        self.playerService = playerService
        self.duration = track.duration
        playerService.statePublisher
            .compactMap { $0 }
            .sink { [weak self] state in self?.apply(state) }
            .store(in: &cancellables)
    }

    func onAppear() {
        guard !hasStarted else { return }
        hasStarted = true
        // Этот трек уже загружен в плеер — показываем текущую позицию, не начиная заново.
        if let state = playerService.state, state.track.id == track.id {
            apply(state)
            return
        }
        playerService.load(track: track)
        playerService.play()
    }

    func playPauseTapped() {
        if isPlaying {
            playerService.pause()
        } else {
            playerService.play()
        }
    }

    func backwardTapped() {
        seek(to: currentTime - Constants.skipInterval)
    }

    func forwardTapped() {
        seek(to: currentTime + Constants.skipInterval)
    }

    func scrubChanged(_ progress: Double) {
        scrubProgress = min(max(0, progress), 1)
    }

    func scrubEnded() {
        guard let progress = scrubProgress else { return }
        // Сначала снимаем жест, иначе apply(state) пропустит обновление времени.
        scrubProgress = nil
        playerService.seek(to: progress * duration)
    }

    private func seek(to time: TimeInterval) {
        playerService.seek(to: min(max(0, time), duration))
    }

    private func apply(_ state: PlaybackState) {
        isPlaying = state.isPlaying
        duration = state.duration
        if scrubProgress == nil {
            currentTime = state.currentTime
        }
    }

    private enum Constants {
        static let skipInterval: TimeInterval = 15
    }
}
