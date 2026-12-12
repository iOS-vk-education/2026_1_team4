//
//  PlayerServiceSpy.swift
//  VK_PetProject_MusicPlayerTests
//
//  Created by Daniil Sukhanov on 04.12.2026.
//

import Foundation
import Combine
@testable import VK_PetProject_MusicPlayer

@MainActor
final class PlayerServiceSpy: PlayerServiceProtocol {
    private let subject = CurrentValueSubject<PlaybackState?, Never>(nil)

    var state: PlaybackState? { subject.value }
    var statePublisher: AnyPublisher<PlaybackState?, Never> { subject.eraseToAnyPublisher() }
    var currentTime: TimeInterval { state?.currentTime ?? 0 }

    private(set) var loadCallCount = 0
    private(set) var playCallCount = 0
    private(set) var pauseCallCount = 0
    private(set) var stopCallCount = 0
    private(set) var seekCalls: [TimeInterval] = []
    private(set) var loadedTrack: Track?

    func load(track: Track) {
        loadCallCount += 1
        loadedTrack = track
    }

    func play() {
        playCallCount += 1
    }

    func pause() {
        pauseCallCount += 1
    }

    func seek(to time: TimeInterval) {
        seekCalls.append(time)
    }

    func stop() {
        stopCallCount += 1
    }

    func emit(_ state: PlaybackState) {
        subject.send(state)
    }
}
