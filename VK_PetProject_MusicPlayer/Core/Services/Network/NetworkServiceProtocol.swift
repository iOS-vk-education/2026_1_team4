//
//  NetworkServiceProtocol.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation

/// Параметры поиска в iTunes Search API.
struct SearchQuery: Sendable, Equatable {
    /// Сужает совпадения по term: название песни, исполнитель или альбом.
    enum Filter: String, Sendable {
        case songTitle = "songTerm"
        case artist = "artistTerm"
        case album = "albumTerm"
    }

    var term: String
    var filter: Filter?
    var country: String
    var limit: Int

    init(term: String, filter: Filter? = nil, country: String = "RU", limit: Int = 25) {
        self.term = term
        self.filter = filter
        self.country = country
        self.limit = limit
    }
}

/// Ошибки сетевого слоя.
enum NetworkError: LocalizedError, Equatable {
    case emptyTerm
    case invalidURL
    case transport(String)
    case invalidResponse
    case decodingFailed
    case notFound

    var errorDescription: String? {
        switch self {
        case .emptyTerm:
            return "Поисковый запрос пуст."
        case .invalidURL:
            return "Не удалось собрать адрес запроса."
        case .transport(let message):
            return "Сетевая ошибка: \(message)"
        case .invalidResponse:
            return "Сервер вернул неожиданный ответ."
        case .decodingFailed:
            return "Не удалось разобрать ответ сервера."
        case .notFound:
            return "Ничего не найдено."
        }
    }
}

/// Сетевой слой каталога iTunes (бесплатный iTunes Search API, без токенов).
protocol NetworkServiceProtocol: Sendable {
    /// Поиск треков; `query.filter` сужает совпадения по названию/исполнителю/альбому.
    func searchSongs(_ query: SearchQuery) async throws -> [RemoteTrack]

    /// Поиск исполнителей.
    func searchArtists(_ query: SearchQuery) async throws -> [RemoteArtist]

    /// Поиск альбомов.
    func searchAlbums(_ query: SearchQuery) async throws -> [RemoteAlbum]

    /// Карточка исполнителя: профиль и топ-треки.
    func artistCard(id: Int) async throws -> ArtistCard

    /// Трек по идентификатору iTunes: ссылка на превью и страница трека.
    func track(id: Int) async throws -> RemoteTrack

    /// Треки альбома по collectionId.
    func albumTracks(id: Int) async throws -> [RemoteTrack]
}
