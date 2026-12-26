//
//  NetworkService.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation


actor NetworkService: NetworkServiceProtocol {
    private let session: URLSession
    private let decoder: JSONDecoder

    init(session: URLSession = .shared) {
        self.session = session
        self.decoder = JSONDecoder()
    }

    // MARK: - Поиск

    func searchSongs(_ query: SearchQuery) async throws -> [RemoteTrack] {
        let url = try Self.searchURL(entity: "song", query: query)
        let response: ITunesResponse = try await fetch(url)
        return response.results.compactMap { ITunesMapper.track(from: $0) }
    }

    func searchArtists(_ query: SearchQuery) async throws -> [RemoteArtist] {
        let url = try Self.searchURL(entity: "musicArtist", query: query)
        let response: ITunesResponse = try await fetch(url)
        return response.results.compactMap { ITunesMapper.artist(from: $0) }
    }

    func searchAlbums(_ query: SearchQuery) async throws -> [RemoteAlbum] {
        let url = try Self.searchURL(entity: "album", query: query)
        let response: ITunesResponse = try await fetch(url)
        return response.results.compactMap { ITunesMapper.album(from: $0) }
    }

    // MARK: - Карточка артиста, трек, альбом

    func artistCard(id: Int) async throws -> ArtistCard {
        let url = try Self.lookupURL(id: id, entity: "song", limit: Limits.topTracksLimit)
        let response: ITunesResponse = try await fetch(url)

        guard let artistItem = response.results.first(where: { $0.wrapperType == "artist" }),
              let artist = ITunesMapper.artist(from: artistItem) else {
            throw NetworkError.notFound
        }

        let tracks = response.results.compactMap { ITunesMapper.track(from: $0) }
        return ArtistCard(artist: artist, topTracks: tracks)
    }

    func track(id: Int) async throws -> RemoteTrack {
        let url = try Self.lookupURL(id: id, entity: "song", limit: nil)
        let response: ITunesResponse = try await fetch(url)

        guard let item = response.results.first(where: { $0.trackId == id }),
              let track = ITunesMapper.track(from: item) else {
            throw NetworkError.notFound
        }
        return track
    }

    func albumTracks(id: Int) async throws -> [RemoteTrack] {
        let url = try Self.lookupURL(id: id, entity: "song", limit: Limits.maxLimit)
        let response: ITunesResponse = try await fetch(url)

        let tracks = response.results.compactMap { ITunesMapper.track(from: $0) }
        guard !tracks.isEmpty else { throw NetworkError.notFound }
        return tracks
    }

    // MARK: - Сетевой запрос

    private func fetch<T: Decodable>(_ url: URL) async throws -> T {
        let data: Data
        let response: URLResponse

        do {
            (data, response) = try await session.data(from: url)
        } catch {
            throw NetworkError.transport(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else {
            throw NetworkError.invalidResponse
        }

        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw NetworkError.decodingFailed
        }
    }

    // MARK: - Сборка URL

    nonisolated static func searchURL(entity: String, query: SearchQuery) throws -> URL {
        guard !query.term.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw NetworkError.emptyTerm
        }

        var items = [
            URLQueryItem(name: "term", value: query.term),
            URLQueryItem(name: "media", value: "music"),
            URLQueryItem(name: "entity", value: entity),
            URLQueryItem(name: "country", value: query.country),
            URLQueryItem(name: "limit", value: String(Self.clampLimit(query.limit))),
        ]
        if let filter = query.filter {
            items.append(URLQueryItem(name: "attribute", value: filter.rawValue))
        }

        return try Self.makeURL(path: "/search", items: items)
    }

    /// Адрес lookup: /lookup?id=…&country=…[&entity=…][&limit=…]
    nonisolated static func lookupURL(id: Int, entity: String?, limit: Int?) throws -> URL {
        var items = [
            URLQueryItem(name: "id", value: String(id)),
            URLQueryItem(name: "country", value: "RU"),
        ]
        if let entity {
            items.append(URLQueryItem(name: "entity", value: entity))
        }
        if let limit {
            items.append(URLQueryItem(name: "limit", value: String(Self.clampLimit(limit))))
        }

        return try Self.makeURL(path: "/lookup", items: items)
    }

    private nonisolated static func makeURL(path: String, items: [URLQueryItem]) throws -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "itunes.apple.com"
        components.path = path
        components.queryItems = items

        guard let url = components.url else { throw NetworkError.invalidURL }
        return url
    }

    /// API принимает limit в диапазоне 1...200; за пределами режет сервер.
    private nonisolated static func clampLimit(_ limit: Int) -> Int {
        min(max(limit, 1), 200)
    }

    // MARK: - Константы

    private nonisolated enum Limits {
        static let maxLimit = 200
        static let topTracksLimit = 25
    }
}
