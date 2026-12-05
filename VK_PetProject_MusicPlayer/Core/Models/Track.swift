//
//  Track.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 02.12.2026.
//

import Foundation

struct Track: Identifiable, Equatable, Sendable {
    let id: UUID
    let title: String
    let artist: String
    let duration: TimeInterval
    let artworkColor: String
    let artworkName: String?

    init(
        id: UUID = UUID(),
        title: String,
        artist: String,
        duration: TimeInterval,
        artworkColor: String,
        artworkName: String? = nil
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.duration = duration
        self.artworkColor = artworkColor
        self.artworkName = artworkName
    }
}
