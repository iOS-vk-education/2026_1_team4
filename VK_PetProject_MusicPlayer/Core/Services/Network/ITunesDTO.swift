//
//  ITunesDTO.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation

// MARK: - DTO ответа API

/// Обёртка ответа iTunes Search/Lookup API.
nonisolated struct ITunesResponse: Decodable, Sendable {
    let resultCount: Int
    let results: [ITunesItem]
}

/// Элемент ответа. iTunes возвращает разнородные записи (трек, альбом,
/// исполнитель) в одном массиве, поэтому поля опциональны и различаются
/// по `wrapperType`/`kind`.
nonisolated struct ITunesItem: Decodable, Sendable {
    let wrapperType: String?
    let kind: String?

    // Исполнитель
    let artistId: Int?
    let artistName: String?
    let artistLinkUrl: String?

    // Альбом (collection)
    let collectionId: Int?
    let collectionName: String?
    let collectionViewUrl: String?
    let trackCount: Int?

    // Трек
    let trackId: Int?
    let trackName: String?
    let trackViewUrl: String?
    let previewUrl: String?
    let trackTimeMillis: Int?

    // Общее
    let artworkUrl100: String?
    let releaseDate: String?
    let primaryGenreName: String?
}

// MARK: - Маппер DTO -> доменные модели

/// Преобразование сырых элементов API в доменные модели.
/// `nonisolated`, чтобы actor-сервис мог вызывать маппер без изоляции MainActor.
nonisolated enum ITunesMapper {
    static let unknownArtist = "Неизвестный исполнитель"

    static func artist(from item: ITunesItem) -> RemoteArtist? {
        guard let id = item.artistId, let name = item.artistName else { return nil }
        return RemoteArtist(
            id: id,
            name: name,
            genre: item.primaryGenreName,
            linkURL: url(item.artistLinkUrl)
        )
    }

    static func track(from item: ITunesItem) -> RemoteTrack? {
        guard let id = item.trackId, let title = item.trackName else { return nil }
        return RemoteTrack(
            id: id,
            title: title,
            artistName: item.artistName ?? unknownArtist,
            artistID: item.artistId,
            albumTitle: item.collectionName,
            albumID: item.collectionId,
            duration: TimeInterval(item.trackTimeMillis ?? 0) / 1000.0,
            genre: item.primaryGenreName,
            releaseDate: date(item.releaseDate),
            artworkURL: artworkURL(item.artworkUrl100),
            previewURL: url(item.previewUrl),
            pageURL: url(item.trackViewUrl)
        )
    }

    static func album(from item: ITunesItem) -> RemoteAlbum? {
        guard let id = item.collectionId, let title = item.collectionName else { return nil }
        return RemoteAlbum(
            id: id,
            title: title,
            artistName: item.artistName ?? unknownArtist,
            artistID: item.artistId,
            trackCount: item.trackCount ?? 0,
            genre: item.primaryGenreName,
            releaseDate: date(item.releaseDate),
            artworkURL: artworkURL(item.artworkUrl100),
            pageURL: url(item.collectionViewUrl)
        )
    }

    // MARK: - Вспомогательные

    /// iTunes отдаёт обложки в 100x100; заменяем размер на 600x600.
    static func artworkURL(_ raw: String?) -> URL? {
        guard let raw else { return nil }
        let replaced = raw.replacingOccurrences(of: "100x100", with: "600x600")
        return URL(string: replaced)
    }

    static func url(_ raw: String?) -> URL? {
        guard let raw, !raw.isEmpty else { return nil }
        return URL(string: raw)
    }

    /// Даты iTunes приходят в формате ISO8601 (например, "1998-02-22T08:00:00Z").
    /// Парсим лениво: некорректная дата не должна ронять декодирование.
    static func date(_ raw: String?) -> Date? {
        guard let raw else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: raw)
    }
}