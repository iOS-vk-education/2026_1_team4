//
//  TrackLibraryServiceMock.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 02.12.2026.
//

import Foundation

@MainActor
final class TrackLibraryServiceMock: TrackLibraryServiceProtocol {
    enum ServiceError: LocalizedError, Equatable {
        case unavailable
        case unknown

        var errorDescription: String? {
            switch self {
            case .unavailable:
                return "Сервис библиотеки временно недоступен."
            case .unknown:
                return "Не удалось загрузить список треков."
            }
        }
    }

    var result: Result<[Track], ServiceError>
    var delay: Duration
    var fetchCallCount = 0
    var importedTracks: [Track] = []

    init(result: Result<[Track], ServiceError> = .success(Track.samples), delay: Duration = .seconds(1)) {
        self.result = result
        self.delay = delay
    }

    private var originals: [UUID: Track] = [:]

    func setMetadata(id: Track.ID, song: RemoteTrack?) async throws {
        var tracks = try result.get()
        guard let index = tracks.firstIndex(where: { $0.id == id }) else { throw ServiceError.unknown }
        let current = tracks[index]
        if let song {
            originals[id] = originals[id] ?? current
            tracks[index] = Track(id: id, title: song.title, artist: song.artistName,
                                  duration: current.duration, artworkColor: current.artworkColor,
                                  artworkURL: song.artworkURL, isFavorite: current.isFavorite,
                                  metadata: TrackMetadata(song))
        } else if var original = originals.removeValue(forKey: id) {
            original.isFavorite = current.isFavorite
            tracks[index] = original
        }
        result = .success(tracks)
    }

    func setFavorite(id: Track.ID, isFavorite: Bool) async throws {
        var tracks = try result.get()
        guard let index = tracks.firstIndex(where: { $0.id == id }) else { return }
        tracks[index].isFavorite = isFavorite
        result = .success(tracks)
    }

    func fetch() async throws -> [Track] {
        fetchCallCount += 1
        if delay != .zero {
            try? await Task.sleep(for: delay)
        }
        return try result.get()
    }

    func importTracks(from urls: [URL]) async throws -> [Track] {
        switch result {
        case .success(let tracks):
            result = .success(tracks + importedTracks)
            return importedTracks
        case .failure(let error):
            throw error
        }
    }

    func addTrack(_ track: Track, fileURL: URL) async throws {
        switch result {
        case .success(let tracks):
            result = .success([track] + tracks)
        case .failure(let error):
            throw error
        }
        fileURLs[track.id] = fileURL
    }

    func delete(ids: Set<Track.ID>) async throws {
        switch result {
        case .success(let tracks):
            result = .success(tracks.filter { !ids.contains($0.id) })
        case .failure(let error):
            throw error
        }
    }

    /// Файлы треков, которые вернёт `fileURL(for:)` (по умолчанию nil).
    var fileURLs: [Track.ID: URL] = [:]

    func fileURL(for id: Track.ID) -> URL? {
        fileURLs[id]
    }
}
