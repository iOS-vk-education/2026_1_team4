//
//  PlayerServiceMock.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 04.12.2026.
//

import Foundation
import Combine

@MainActor
final class PlayerServiceMock: PlayerServiceProtocol {
    @Published private(set) var state: PlaybackState?
    var statePublisher: AnyPublisher<PlaybackState?, Never> { $state.eraseToAnyPublisher() }
    var currentTime: TimeInterval { state?.currentTime ?? 0 }

    private var tickTask: Task<Void, Never>?

    func load(track: Track) {
        pause()
        state = PlaybackState(track: track, isPlaying: false, currentTime: 0, duration: track.duration)
    }

    func play() {
        guard var current = state, !current.isPlaying else { return }
        current.isPlaying = true
        state = current
        startTicking()
    }

    func pause() {
        tickTask?.cancel()
        tickTask = nil
        guard var current = state else { return }
        current.isPlaying = false
        state = current
    }

    func seek(to time: TimeInterval) {
        guard var current = state else { return }
        current.currentTime = min(max(0, time), current.duration)
        state = current
    }

    func stop() {
        pause()
        seek(to: 0)
    }

    deinit { tickTask?.cancel() }

    private func startTicking() {
        tickTask?.cancel()
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(Constants.tickSeconds))
                } catch {
                    return
                }
                self?.tick()
            }
        }
    }

    private func tick() {
        guard var current = state, current.isPlaying else { return }
        current.currentTime += Constants.tickSeconds
        if current.currentTime >= current.duration {
            current.currentTime = current.duration
            current.isPlaying = false
            tickTask?.cancel()
            tickTask = nil
        }
        state = current
    }

    private enum Constants {
        static let tickSeconds: TimeInterval = 0.5
    }
}
