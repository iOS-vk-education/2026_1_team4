//
//  TrackLibraryServiceProtocol.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 02.12.2026.
//

import Foundation

@MainActor
protocol TrackLibraryServiceProtocol {
    associatedtype ErrorType: Error

    func fetch() async -> Result<[Track], ErrorType>

    /// Копирует аудио в хранилище и сохраняет метаданные; исходные файлы не трогает.
    func importTracks(from urls: [URL]) async -> Result<[Track], ErrorType>

    /// Удаляет треки из библиотеки вместе с копиями аудио в контейнере.
    func delete(ids: Set<Track.ID>) async -> Result<Void, ErrorType>
}
