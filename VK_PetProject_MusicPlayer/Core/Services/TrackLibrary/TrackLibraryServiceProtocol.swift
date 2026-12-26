//
//  TrackLibraryServiceProtocol.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 02.12.2026.
//

import Foundation

@MainActor
protocol TrackLibraryServiceProtocol {
    /// nil снимает наложенные данные, не меняя локальный аудиофайл.
    func setMetadata(id: Track.ID, song: RemoteTrack?) async throws
    func setFavorite(id: Track.ID, isFavorite: Bool) async throws
    func fetch() async throws -> [Track]

    /// Копирует аудио в хранилище и сохраняет метаданные; исходные файлы не трогает.
    func importTracks(from urls: [URL]) async throws -> [Track]

    /// Добавляет трек с готовым аудиофайлом и заданными метаданными
    /// (импорт композиции из iTunes в библиотеку треков).
    /// Удалённая обложка скачивается в хранилище библиотеки; если загрузка
    /// не удалась, трек всё равно добавляется с плейсхолдером.
    func addTrack(_ track: Track, fileURL: URL) async throws

    /// Удаляет треки из библиотеки вместе с копиями аудио в контейнере.
    func delete(ids: Set<Track.ID>) async throws

    /// Путь к аудиофайлу трека в хранилище библиотеки; nil, если файл не найден.
    /// Нужен для прослушивания выбранной композиции в пикере музыки воспоминания.
    func fileURL(for id: Track.ID) -> URL?
}
