//
//  NetworkServiceMock.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation

@MainActor
final class NetworkServiceMock: NetworkServiceProtocol {
    // MARK: - Настройка результатов

    var songsResult: [RemoteTrack] = []
    var artistsResult: [RemoteArtist] = []
    var albumsResult: [RemoteAlbum] = []
    var artistCardResult: ArtistCard?
    var trackResult: RemoteTrack?
    var albumTracksResult: [RemoteTrack] = []

    /// Если задана — все методы её выбрасывают.
    var error: NetworkError?
    /// Искусственная задержка ответа.
    var delay: Duration = .zero

    // MARK: - Счётчики вызовов

    private(set) var searchCallCount = 0
    private(set) var lookupCallCount = 0
    /// Последний поисковый запрос: проверяет debounce и отмену устаревших запросов.
    private(set) var lastSearchQuery: SearchQuery?

    // MARK: - Поиск

    func searchSongs(_ query: SearchQuery) async throws -> [RemoteTrack] {
        searchCallCount += 1
        lastSearchQuery = query
        return try await respond(with: songsResult)
    }

    func searchArtists(_ query: SearchQuery) async throws -> [RemoteArtist] {
        searchCallCount += 1
        return try await respond(with: artistsResult)
    }

    func searchAlbums(_ query: SearchQuery) async throws -> [RemoteAlbum] {
        searchCallCount += 1
        return try await respond(with: albumsResult)
    }

    // MARK: - Lookup

    func artistCard(id: Int) async throws -> ArtistCard {
        lookupCallCount += 1
        return try await respond(with: artistCardResult)
    }

    func track(id: Int) async throws -> RemoteTrack {
        lookupCallCount += 1
        return try await respond(with: trackResult)
    }

    func albumTracks(id: Int) async throws -> [RemoteTrack] {
        lookupCallCount += 1
        return try await respond(with: albumTracksResult)
    }

    // MARK: - Поведение

    private func respond<T>(with value: T?) async throws -> T {
        if delay != .zero {
            try await Task.sleep(for: delay)
        }
        if let error {
            throw error
        }
        guard let value else {
            throw NetworkError.notFound
        }
        return value
    }
}
