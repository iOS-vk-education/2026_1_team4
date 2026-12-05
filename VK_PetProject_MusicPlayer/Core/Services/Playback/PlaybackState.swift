//
//  PlaybackState.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 04.12.2026.
//

import Foundation

struct PlaybackState: Equatable, Sendable {
    let track: Track
    var isPlaying: Bool
    var currentTime: TimeInterval
    var duration: TimeInterval
}
