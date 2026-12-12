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
            }
        }
    }

    private let rootURL: URL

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
            if let exportedFile = removed.exportedFile {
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

    /// Удаляет папки и файлы воспоминания; отсутствующие пути пропускает.
    static func removeMemoryFiles(_ relativePaths: [String], rootURL: URL) {
        for relativePath in relativePaths {
            let url = rootURL.appendingPathComponent(relativePath)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            try? FileManager.default.removeItem(at: url)
        }
    }
}