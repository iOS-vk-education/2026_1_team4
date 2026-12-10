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

    func fetch() async -> Result<[Track], ServiceError> {
        fetchCallCount += 1
        if delay != .zero {
            try? await Task.sleep(for: delay)
        }
        return result
    }

    func importTracks(from urls: [URL]) async -> Result<[Track], ServiceError> {
        switch result {
        case .success(let tracks):
            result = .success(tracks + importedTracks)
            return .success(importedTracks)
        case .failure(let error):
            return .failure(error)
        }
    }

    func delete(ids: Set<Track.ID>) async -> Result<Void, ServiceError> {
        switch result {
        case .success(let tracks):
            result = .success(tracks.filter { !ids.contains($0.id) })
            return .success(())
        case .failure(let error):
            return .failure(error)
        }
    }
}
