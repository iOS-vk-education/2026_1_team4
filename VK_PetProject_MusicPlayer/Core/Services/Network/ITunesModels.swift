//
//  ITunesModels.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation

/// Исполнитель из каталога iTunes.
struct RemoteArtist: Identifiable, Hashable, Sendable {
    let id: Int
    let name: String
    let genre: String?
    let linkURL: URL?
}

/// Трек из каталога iTunes.
struct RemoteTrack: Identifiable, Hashable, Sendable {
    let id: Int
    let title: String
    let artistName: String
    let artistID: Int?
    let albumTitle: String?
    let albumID: Int?
    let duration: TimeInterval
    let genre: String?
    let releaseDate: Date?
    /// Обложка повышенного разрешения (600x600).
    let artworkURL: URL?
    /// Ссылка на 30-секундное превью трека (m4a).
    let previewURL: URL?
    /// Ссылка на страницу трека в Apple Music.
    let pageURL: URL?
}

/// Альбом из каталога iTunes.
struct RemoteAlbum: Identifiable, Hashable, Sendable {
    let id: Int
    let title: String
    let artistName: String
    let artistID: Int?
    let trackCount: Int
    let genre: String?
    let releaseDate: Date?
    let artworkURL: URL?
    let pageURL: URL?
}

/// Карточка исполнителя: профиль и топ-треки.
struct ArtistCard: Hashable, Sendable {
    let artist: RemoteArtist
    let topTracks: [RemoteTrack]
}