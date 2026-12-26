//
//  MemoryArchiveService.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation

@MainActor
final class MemoryArchiveService: MemoryArchiveServiceProtocol {
    enum ServiceError: LocalizedError, Equatable {
        case storageUnavailable
        case manifestCorrupted
        case saveFailed
        case deleteFailed
        case memoryNotFound

        var errorDescription: String? {
            switch self {
            case .storageUnavailable:
                return "Не удалось получить доступ к хранилищу воспоминаний."
            case .manifestCorrupted:
                return "Файл метаданных воспоминаний повреждён."
            case .saveFailed:
                return "Не удалось сохранить воспоминание."
            case .deleteFailed:
                return "Не удалось удалить воспоминание."
            case .memoryNotFound:
                return "Воспоминание не найдено."
            }
        }
    }

    let rootURL: URL

    init(rootURL: URL) {
        self.rootURL = rootURL
    }

    func fetch() async throws -> [Memory] {
        let rootURL = self.rootURL
        do {
            return try await Task.detached {
                try FileStorage.readManifest(rootURL: rootURL)
            }.value
        } catch is DecodingError {
            throw ServiceError.manifestCorrupted
        } catch {
            throw ServiceError.storageUnavailable
        }
    }

    func memory(id: Memory.ID) async throws -> Memory? {
        try await fetch().first(where: { $0.id == id })
    }

    func save(_ memory: Memory) async throws {
        let rootURL = self.rootURL
        do {
            try await Task.detached {
                try FileStorage.saving(memory, rootURL: rootURL)
            }.value
        } catch is DecodingError {
            // Манифест повреждён: не перезаписываем его, иначе потеряем уже сохранённые воспоминания.
            throw ServiceError.manifestCorrupted
        } catch {
            throw ServiceError.saveFailed
        }
    }

    func updatePostcard(id: Memory.ID, with update: PostcardUpdate) async throws -> PostcardUpdateResult {
        let rootURL = self.rootURL
        do {
            return try await Task.detached {
                try FileStorage.updatingPostcard(id: id, update: update, rootURL: rootURL)
            }.value
        } catch is DecodingError {
            // Манифест повреждён: не перезаписываем его, иначе потеряем уже сохранённые воспоминания.
            throw ServiceError.manifestCorrupted
        } catch let error as ServiceError {
            throw error
        } catch {
            throw ServiceError.saveFailed
        }
    }

    func delete(id: Memory.ID) async throws {
        let rootURL = self.rootURL
        let relatedPaths: [String]
        do {
            relatedPaths = try await Task.detached {
                try FileStorage.removing(id: id, rootURL: rootURL)
            }.value
        } catch is DecodingError {
            throw ServiceError.manifestCorrupted
        } catch {
            throw ServiceError.deleteFailed
        }

        // Сначала манифест, потом файлы: сбой удаления файла не вернёт воспоминание в список.
        await Task.detached {
            FileStorage.removeMemoryFiles(relatedPaths, rootURL: rootURL)
        }.value
    }

    func addMedia(memoryID: Memory.ID, files: [MediaImportFile]) async throws -> Memory {
        let rootURL = self.rootURL
        do {
            return try await Task.detached {
                try FileStorage.addingMedia(memoryID: memoryID, files: files, rootURL: rootURL)
            }.value
        } catch is DecodingError {
            throw ServiceError.manifestCorrupted
        } catch ServiceError.memoryNotFound {
            throw ServiceError.memoryNotFound
        } catch {
            throw ServiceError.saveFailed
        }
    }

    func removeMedia(memoryID: Memory.ID, mediaIDs: [UUID]) async throws -> Memory {
        let rootURL = self.rootURL
        let removedPaths: [String]
        let updated: Memory
        do {
            (updated, removedPaths) = try await Task.detached {
                try FileStorage.removingMedia(memoryID: memoryID, mediaIDs: mediaIDs, rootURL: rootURL)
            }.value
        } catch is DecodingError {
            throw ServiceError.manifestCorrupted
        } catch ServiceError.memoryNotFound {
            throw ServiceError.memoryNotFound
        } catch {
            throw ServiceError.saveFailed
        }

        // Сначала манифест, потом файлы: сбой удаления не вернёт медиа в запись.
        await Task.detached {
            FileStorage.removeMemoryFiles(removedPaths, rootURL: rootURL)
        }.value
        return updated
    }
}

// MARK: - Файловые операции

private nonisolated enum FileStorage {
    static let manifestName = "memories.json"
    static let mediaDirectoryName = "Media"
    static let exportDirectoryName = "Export"

    static let manifestLock = NSLock()

    static func readManifest(rootURL: URL) throws -> [Memory] {
        let manifestURL = rootURL.appendingPathComponent(manifestName)
        guard FileManager.default.fileExists(atPath: manifestURL.path) else { return [] }

        let data = try Data(contentsOf: manifestURL)
        return try JSONDecoder().decode([Memory].self, from: data)
    }

    static func writeManifest(_ memories: [Memory], rootURL: URL) throws {
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(memories)
        try data.write(to: rootURL.appendingPathComponent(manifestName), options: .atomic)
    }

    /// Создаёт или обновляет запись под общей блокировкой: чтение и запись манифеста — одна пара.
    static func saving(_ memory: Memory, rootURL: URL) throws {
        try manifestLock.withLock {
            var current = try readManifest(rootURL: rootURL)
            if let index = current.firstIndex(where: { $0.id == memory.id }) {
                current[index] = memory
            } else {
                current.append(memory)
            }
            try writeManifest(current, rootURL: rootURL)
        }
    }

    /// Обновляет только поля открытки в актуальной записи: медиа, музыка и порядок кадров
    /// остаются из манифеста, даже если редактор открыт со старой копией воспоминания.
    static func updatingPostcard(id: Memory.ID, update: PostcardUpdate, rootURL: URL) throws -> PostcardUpdateResult {
        try manifestLock.withLock {
            var current = try readManifest(rootURL: rootURL)
            guard let index = current.firstIndex(where: { $0.id == id }) else {
                throw MemoryArchiveService.ServiceError.memoryNotFound
            }

            let previousExport = current[index].exportedFile
            current[index].templateID = update.templateID
            current[index].title = update.title
            current[index].details = update.details
            current[index].eventDate = update.eventDate
            current[index].exportedFile = update.exportedFile
            current[index].postcardSettings = update.postcardSettings
            try writeManifest(current, rootURL: rootURL)

            let replacedExport = previousExport.flatMap { path in
                path.isEmpty || path == update.exportedFile ? nil : path
            }
            return PostcardUpdateResult(memory: current[index], replacedExport: replacedExport)
        }
    }

    /// Удаляет запись из манифеста и возвращает относительные пути связанных файлов.
    static func removing(id: Memory.ID, rootURL: URL) throws -> [String] {
        try manifestLock.withLock {
            let current = try readManifest(rootURL: rootURL)
            guard let removed = current.first(where: { $0.id == id }) else { return [] }

            let remaining = current.filter { $0.id != id }
            try writeManifest(remaining, rootURL: rootURL)

            var paths = [
                "\(mediaDirectoryName)/\(id.uuidString)",
                "\(exportDirectoryName)/\(id.uuidString)"
            ]
            if removed.shareURL(in: rootURL) != nil, let exportedFile = removed.exportedFile {
                paths.append(exportedFile)
            }
            // Скачанная музыка воспоминания (iTunes) — тоже связанный файл.
            if case let .remote(_, _, _, _, _, audioFileRelativePath)? = removed.music,
               let audioFileRelativePath {
                paths.append(audioFileRelativePath)
            }
            return paths
        }
    }

    /// Копирует медиа в `Media/<id>/` и обновляет запись манифеста.
    /// Копирование потоковое, оригиналы в память не читаются.
    /// При сбое уже скопированные файлы удаляются, манифест не пишется.
    static func addingMedia(memoryID: Memory.ID, files: [MediaImportFile], rootURL: URL) throws -> Memory {
        try manifestLock.withLock {
            var current = try readManifest(rootURL: rootURL)
            guard let index = current.firstIndex(where: { $0.id == memoryID }) else {
                throw MemoryArchiveService.ServiceError.memoryNotFound
            }

            var copiedPaths: [String] = []
            var order = current[index].timeline.map(\.id)
            var photosToAdd: [MemoryMediaItem] = []
            var videosToAdd: [MemoryMediaItem] = []
            do {
                for file in files {
                    let itemID = UUID()
                    let relativePath = "\(mediaDirectoryName)/\(memoryID.uuidString)/\(itemID.uuidString).\(fileExtension(of: file))"
                    let destinationURL = rootURL.appendingPathComponent(relativePath)
                    try FileManager.default.createDirectory(
                        at: destinationURL.deletingLastPathComponent(),
                        withIntermediateDirectories: true
                    )
                    try FileManager.default.copyItem(at: file.sourceURL, to: destinationURL)
                    copiedPaths.append(destinationURL.path)

                    let byteSize = (try? FileManager.default.attributesOfItem(atPath: destinationURL.path))?[.size] as? Int64
                    let item = MemoryMediaItem(
                        id: itemID,
                        relativePath: relativePath,
                        duration: file.isVideo ? file.duration : nil,
                        byteSize: byteSize
                    )
                    order.append(item.id)
                    if file.isVideo {
                        videosToAdd.append(item)
                    } else {
                        photosToAdd.append(item)
                    }
                }
                current[index].mediaOrder = order
                if var only = current[index].musicClips?.first, current[index].musicClips?.count == 1,
                   only.first == 0, only.last == max(0, current[index].photos.count + current[index].videos.count - 1) {
                    only.last = order.count - 1
                    current[index].setClips([only])
                }
                current[index].photos.append(contentsOf: photosToAdd)
                current[index].videos.append(contentsOf: videosToAdd)
                try writeManifest(current, rootURL: rootURL)
            } catch {
                // Манифест не обновлён или обновлён частично: убираем копии, чтобы не оставлять мусор.
                for path in copiedPaths {
                    try? FileManager.default.removeItem(atPath: path)
                }
                throw error
            }
            return current[index]
        }
    }

    /// Удаляет медиа из записи и возвращает обновлённое воспоминание
    /// с относительными путями удалённых файлов.
    static func removingMedia(memoryID: Memory.ID, mediaIDs: [UUID], rootURL: URL) throws -> (Memory, [String]) {
        try manifestLock.withLock {
            var current = try readManifest(rootURL: rootURL)
            guard let index = current.firstIndex(where: { $0.id == memoryID }) else {
                throw MemoryArchiveService.ServiceError.memoryNotFound
            }

            let ids = Set(mediaIDs)
            let removedPaths = (current[index].photos + current[index].videos)
                .filter { ids.contains($0.id) }
                .map(\.relativePath)

            current[index].mediaOrder?.removeAll { ids.contains($0) }
            current[index].photos.removeAll { ids.contains($0.id) }
            current[index].videos.removeAll { ids.contains($0.id) }
            if current[index].musicClips != nil {
                let remaining = current[index].clips
                current[index].setClips(remaining)
            }
            try writeManifest(current, rootURL: rootURL)
            return (current[index], removedPaths)
        }
    }

    /// Расширение файла для хранилища: из имени в галерее, иначе — тип медиа.
    static func fileExtension(of file: MediaImportFile) -> String {
        let pathExtension = (file.suggestedFilename as NSString).pathExtension.lowercased()
        guard !pathExtension.isEmpty else {
            return file.isVideo ? "mov" : "jpg"
        }
        return pathExtension
    }

    /// Удаляет папки и файлы воспоминания; отсутствующие пути пропускает.
    static func removeMemoryFiles(_ relativePaths: [String], rootURL: URL) {
        for relativePath in relativePaths {
            let url = rootURL.appendingPathComponent(relativePath)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            try? FileManager.default.removeItem(at: url)
        }
    }
}
