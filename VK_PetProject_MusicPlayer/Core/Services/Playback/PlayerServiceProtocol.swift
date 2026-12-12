//
//  PlayerServiceProtocol.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 04.12.2026.
//

import Foundation
import Combine

@MainActor
protocol PlayerServiceProtocol: AnyObject {
    var state: PlaybackState? { get }
    var statePublisher: AnyPublisher<PlaybackState?, Never> { get }
    /// Живая позиция воспроизведения — для skip-кнопок, не зависящая от частоты тиков.
    var currentTime: TimeInterval { get }

    func load(track: Track)
    func play()
    func pause()
    func seek(to time: TimeInterval)
    func stop()
}
