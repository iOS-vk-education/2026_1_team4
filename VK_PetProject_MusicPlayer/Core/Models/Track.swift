//
//  Track.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 02.12.2026.
//

import Foundation
import SwiftUI

enum TrackArtwork: Hashable, Sendable {
    case remote(URL) // берем из API
    case local(URL) // скачанная обложка в хранилище библиотеки
    case asset(String)    // из ассетов
    case placeholder(Color) // иконка + цвет
}

struct Track: Identifiable, Equatable, Sendable {
    let id: UUID
    let title: String
    let artist: String
    let duration: TimeInterval
    let artworkColor: Color
    var isFavorite: Bool
    let artwork: TrackArtwork
    /// Идентификатор трека в iTunes для точного сопоставления с поисковой выдачей.
    /// nil — локально импортированный трек или старая запись без сохранённого ID.
    let remoteTrackID: Int?

    init(
        id: UUID = UUID(),
        title: String,
        artist: String,
        duration: TimeInterval,
        artworkColor: Color,
        artworkName: String? = nil,
        artworkURL: URL? = nil,
        artworkFileURL: URL? = nil,
        remoteTrackID: Int? = nil,
        isFavorite: Bool = false
    ) {
        self.id = id
        self.isFavorite = isFavorite
        self.title = title
        self.artist = artist
        self.duration = duration
        self.artworkColor = artworkColor
        self.remoteTrackID = remoteTrackID
        
        if let fileURL = artworkFileURL {
            self.artwork = .local(fileURL)
        } else if let url = artworkURL {
            self.artwork = .remote(url)
        } else if let name = artworkName {
            self.artwork = .asset(name)
        } else {
            self.artwork = .placeholder(artworkColor)
        }
    }
}
