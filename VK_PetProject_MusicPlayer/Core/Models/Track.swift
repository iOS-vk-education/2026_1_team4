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

nonisolated struct TrackMetadata: Codable, Equatable, Sendable {
    let id: Int
    let title: String
    let artist: String
    let album: String?
    let genre: String?
    let releaseDate: Date?
    var artworkID: UUID?

    init(_ song: RemoteTrack) {
        id = song.id
        title = song.title
        artist = song.artistName
        album = song.albumTitle
        genre = song.genre
        releaseDate = song.releaseDate
    }

    var artworkPath: String? { artworkID.map { "Artwork/\($0.uuidString).image" } }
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
    let metadata: TrackMetadata?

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
        isFavorite: Bool = false,
        metadata: TrackMetadata? = nil
    ) {
        self.id = id
        self.isFavorite = isFavorite
        self.metadata = metadata
        self.title = metadata?.title ?? title
        self.artist = metadata?.artist ?? artist
        self.duration = duration
        self.artworkColor = artworkColor
        self.remoteTrackID = metadata?.id ?? remoteTrackID
        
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
