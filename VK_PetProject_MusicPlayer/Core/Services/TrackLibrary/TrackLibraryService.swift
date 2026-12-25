//
//  TrackLibraryService.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 11.12.2026.
//

import Foundation
import AVFoundation
import CoreMedia
import UIKit

@MainActor
final class TrackLibraryService: TrackLibraryServiceProtocol {
    enum ServiceError: LocalizedError, Equatable {
        case storageUnavailable
        case importFailed
        case deleteFailed

        var errorDescription: String? {
            switch self {
            case .storageUnavailable:
                return "Не удалось прочитать библиотеку."
            case .importFailed:
                return "Не удалось добавить треки в библиотеку."
            case .deleteFailed:
                return "Не удалось удалить треки."
            }
        }
    }

    private let rootURL: URL
    private let artworkDownloader: any ArtworkDownloading
    private var records: [StoredTrack] = []

    init(rootURL: URL, artworkDownloader: any ArtworkDownloading = URLSessionArtworkDownloader()) {
        self.rootURL = rootURL
        self.artworkDownloader = artworkDownloader
    }

    func fetch() async throws -> [Track] {
        do {
            let loaded = try await Task.detached {
                try FileStorage.readManifest(rootURL: self.rootURL)
            }.value
            records = loaded
            return loaded.map { makeTrack(from: $0) }
        } catch {
            throw ServiceError.storageUnavailable
        }
    }

    func importTracks(from urls: [URL]) async throws -> [Track] {
        guard !urls.isEmpty else { return [] }

        // Копирование MP3 и чтение метаданных — до блокировки: внутри withLock не будет await.
        var imported: [StoredTrack] = []
        for url in urls {
            // Без security-scoped доступа файл из «Файлов» не скопируется.
            let didAccess = url.startAccessingSecurityScopedResource()
            defer {
                if didAccess { url.stopAccessingSecurityScopedResource() }
            }
            guard let record = try? await FileStorage.importTrack(from: url, rootURL: rootURL) else { continue }
            imported.append(record)
        }
        guard !imported.isEmpty else { throw ServiceError.importFailed }

        do {
            records = try FileStorage.adding(imported, rootURL: rootURL)
        } catch {
            try? await FileStorage.removeFiles(imported.map(\.relativePath), rootURL: rootURL)
            throw ServiceError.importFailed
        }
        return imported.map { makeTrack(from: $0) }
    }

    func addTrack(_ track: Track, fileURL: URL) async throws {
        // Обложка скачивается отдельно: её отсутствие не должно отменять импорт аудио.
        let artwork = try await downloadedArtwork(for: track)
        let rootURL = self.rootURL
        let record: StoredTrack
        do {
            record = try await Task.detached {
                try await FileStorage.addTrack(
                    id: track.id,
                    title: track.title,
                    artist: track.artist,
                    duration: track.duration,
                    isFavorite: track.isFavorite,
                    remoteTrackID: track.remoteTrackID,
                    artwork: artwork,
                    sourceURL: fileURL,
                    rootURL: rootURL
                )
            }.value
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw ServiceError.importFailed
        }

        do {
            records = try FileStorage.adding([record], rootURL: rootURL)
        } catch {
            var createdPaths = [record.relativePath]
            if let artworkPath = record.artworkRelativePath {
                createdPaths.append(artworkPath)
            }
            try? await FileStorage.removeFiles(createdPaths, rootURL: rootURL)
            throw ServiceError.importFailed
        }
    }

    func setFavorite(id: Track.ID, isFavorite: Bool) async throws {
        records = try FileStorage.settingFavorite(id: id, isFavorite: isFavorite, rootURL: rootURL)
    }

    func delete(ids: Set<Track.ID>) async throws {
        guard !ids.isEmpty else { return }

        do {
            let result = try FileStorage.removing(ids: ids, rootURL: rootURL)
            records = result.remaining
            // Сначала манифест, потом файлы: сбой удаления файла не вернёт трек в список.
            try? await FileStorage.removeFiles(result.removedPaths, rootURL: rootURL)
        } catch {
            throw ServiceError.deleteFailed
        }
    }

    func fileURL(for id: Track.ID) -> URL? {
        guard let record = records.first(where: { $0.id == id }) else { return nil }
        return rootURL.appendingPathComponent(record.relativePath)
    }

    private func makeTrack(from record: StoredTrack) -> Track {
        let artworkFileURL = record.artworkRelativePath
            .map { rootURL.appendingPathComponent($0) }
            .flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
        return Track(
            id: record.id,
            title: record.title,
            artist: record.artist,
            duration: record.duration,
            artworkColor: AppColors.artworkPlaceholder,
            artworkFileURL: artworkFileURL,
            remoteTrackID: record.remoteTrackID,
            isFavorite: record.isFavorite
        )
    }

    /// Скачивает и проверяет удалённую обложку. Любая сетевая ошибка или
    /// некорректные данные дают nil — трек добавится с плейсхолдером.
    private func downloadedArtwork(for track: Track) async throws -> DownloadedArtwork? {
        guard case .remote(let sourceURL) = track.artwork else { return nil }
        let data: Data
        do {
            data = try await artworkDownloader.download(from: sourceURL)
        } catch {
            if Task.isCancelled || error is CancellationError {
                throw CancellationError()
            }
            return nil
        }
        guard !Task.isCancelled else { throw CancellationError() }
        guard !data.isEmpty, UIImage(data: data) != nil else { return nil }

        let fileExtension = sourceURL.pathExtension.lowercased().filter { $0.isLetter || $0.isNumber }
        return DownloadedArtwork(data: data, fileExtension: fileExtension.isEmpty ? "jpg" : fileExtension)
    }
}

// MARK: - Запись манифеста

/// Скачанные данные обложки и расширение для файла в хранилище библиотеки.
private nonisolated struct DownloadedArtwork: Sendable {
    let data: Data
    let fileExtension: String
}

private nonisolated struct StoredTrack: Codable, Sendable {
    let id: UUID
    let relativePath: String
    let title: String
    let artist: String
    let duration: TimeInterval
    var isFavorite = false
    var artworkRelativePath: String? = nil
    var remoteTrackID: Int? = nil
}

extension StoredTrack {
    nonisolated init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        relativePath = try values.decode(String.self, forKey: .relativePath)
        title = try values.decode(String.self, forKey: .title)
        artist = try values.decode(String.self, forKey: .artist)
        duration = try values.decode(TimeInterval.self, forKey: .duration)
        isFavorite = try values.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
        artworkRelativePath = try values.decodeIfPresent(String.self, forKey: .artworkRelativePath)
        remoteTrackID = try values.decodeIfPresent(Int.self, forKey: .remoteTrackID)
    }
}

// MARK: - Файловые операции

private nonisolated enum FileStorage {
    static let manifestName = "library.json"
    static let audioDirectoryName = "Audio"
    static let artworkDirectoryName = "Artwork"
    static let fallbackExtension = "m4a"
    static let unknownArtist = "Неизвестный исполнитель"

    static let manifestLock = NSLock()

    static func readManifest(rootURL: URL) throws -> [StoredTrack] {
        let manifestURL = rootURL.appendingPathComponent(manifestName)
        guard FileManager.default.fileExists(atPath: manifestURL.path) else { return [] }

        let data = try Data(contentsOf: manifestURL)
        let records = try JSONDecoder().decode([StoredTrack].self, from: data)
        return records.filter { record in
            FileManager.default.fileExists(atPath: rootURL.appendingPathComponent(record.relativePath).path)
        }
    }

    static func writeManifest(_ records: [StoredTrack], rootURL: URL) throws {
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(records)
        try data.write(to: rootURL.appendingPathComponent(manifestName), options: .atomic)
    }

    static func adding(_ newRecords: [StoredTrack], rootURL: URL) throws -> [StoredTrack] {
        try manifestLock.withLock {
            var current = try readManifest(rootURL: rootURL)
            current += newRecords
            try writeManifest(current, rootURL: rootURL)
            return current
        }
    }

    static func settingFavorite(id: UUID, isFavorite: Bool, rootURL: URL) throws -> [StoredTrack] {
        try manifestLock.withLock {
            var current = try readManifest(rootURL: rootURL)
            guard let index = current.firstIndex(where: { $0.id == id }) else { return current }
            current[index].isFavorite = isFavorite
            try writeManifest(current, rootURL: rootURL)
            return current
        }
    }

    static func removing(ids: Set<UUID>, rootURL: URL) throws -> (remaining: [StoredTrack], removedPaths: [String]) {
        try manifestLock.withLock {
            let current = try readManifest(rootURL: rootURL)
            let removed = current.filter { ids.contains($0.id) }
            let remaining = current.filter { !ids.contains($0.id) }
            try writeManifest(remaining, rootURL: rootURL)
            let removedPaths = removed.flatMap { record -> [String] in
                var paths = [record.relativePath]
                if let artworkPath = record.artworkRelativePath, !artworkPath.isEmpty {
                    paths.append(artworkPath)
                }
                return paths
            }
            return (remaining, removedPaths)
        }
    }

    @concurrent
    static func importTrack(from sourceURL: URL, rootURL: URL) async throws -> StoredTrack {
        let audioDirectory = rootURL.appendingPathComponent(audioDirectoryName, isDirectory: true)
        try FileManager.default.createDirectory(at: audioDirectory, withIntermediateDirectories: true)

        let id = UUID()
        let pathExtension = sourceURL.pathExtension.isEmpty ? fallbackExtension : sourceURL.pathExtension
        let relativePath = "\(audioDirectoryName)/\(id.uuidString).\(pathExtension)"
        let destinationURL = rootURL.appendingPathComponent(relativePath)

        try FileManager.default.copyItem(at: sourceURL, to: destinationURL)

        do {
            let metadata = try await readMetadata(at: destinationURL)
            return StoredTrack(
                id: id,
                relativePath: relativePath,
                title: metadata.title ?? sourceURL.deletingPathExtension().lastPathComponent,
                artist: metadata.artist ?? unknownArtist,
                duration: metadata.duration
            )
        } catch {
            try? FileManager.default.removeItem(at: destinationURL)
            throw error
        }
    }

    /// Копирует готовый аудиофайл и возвращает запись манифеста с заданными метаданными.
    @concurrent
    static func addTrack(
        id: UUID,
        title: String,
        artist: String,
        duration: TimeInterval,
        isFavorite: Bool,
        remoteTrackID: Int?,
        artwork: DownloadedArtwork?,
        sourceURL: URL,
        rootURL: URL
    ) async throws -> StoredTrack {
        let audioDirectory = rootURL.appendingPathComponent(audioDirectoryName, isDirectory: true)
        try FileManager.default.createDirectory(at: audioDirectory, withIntermediateDirectories: true)

        let pathExtension = sourceURL.pathExtension.isEmpty ? fallbackExtension : sourceURL.pathExtension
        let relativePath = "\(audioDirectoryName)/\(id.uuidString).\(pathExtension)"
        let destinationURL = rootURL.appendingPathComponent(relativePath)
        try FileManager.default.copyItem(at: sourceURL, to: destinationURL)

        var artworkRelativePath: String?
        if let artwork {
            let artworkDirectory = rootURL.appendingPathComponent(artworkDirectoryName, isDirectory: true)
            let artworkPath = "\(artworkDirectoryName)/\(id.uuidString).\(artwork.fileExtension)"
            let artworkURL = rootURL.appendingPathComponent(artworkPath)
            do {
                try FileManager.default.createDirectory(at: artworkDirectory, withIntermediateDirectories: true)
                try artwork.data.write(to: artworkURL, options: .atomic)
                artworkRelativePath = artworkPath
            } catch {
                // Без обложки трек остаётся полноценным: покажем плейсхолдер.
                try? FileManager.default.removeItem(at: artworkURL)
                artworkRelativePath = nil
            }
        }

        return StoredTrack(
            id: id,
            relativePath: relativePath,
            title: title,
            artist: artist,
            duration: duration,
            isFavorite: isFavorite,
            artworkRelativePath: artworkRelativePath,
            remoteTrackID: remoteTrackID
        )
    }

    @concurrent
    static func removeFiles(_ relativePaths: [String], rootURL: URL) async throws {
        for relativePath in relativePaths {
            let url = rootURL.appendingPathComponent(relativePath)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            try FileManager.default.removeItem(at: url)
        }
    }

    private struct Metadata: Sendable {
        let title: String?
        let artist: String?
        let duration: TimeInterval
    }

    private static func readMetadata(at url: URL) async throws -> Metadata {
        let asset = AVURLAsset(url: url)
        let seconds = try await asset.load(.duration).seconds
        let commonMetadata = try await asset.load(.commonMetadata)

        var title: String?
        var artist: String?
        for item in commonMetadata {
            guard let key = item.commonKey else { continue }
            if key == .commonKeyTitle {
                title = try await item.load(.stringValue)
            } else if key == .commonKeyArtist {
                artist = try await item.load(.stringValue)
            }
        }

        return Metadata(
            title: title.flatMap { $0.isEmpty ? nil : $0 },
            artist: artist.flatMap { $0.isEmpty ? nil : $0 },
            duration: seconds.isFinite ? max(0, seconds) : 0
        )
    }
}
