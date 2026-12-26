//
//  MemoryArchiveServiceMock.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation

@MainActor
final class MemoryArchiveServiceMock: MemoryArchiveServiceProtocol {
    enum ServiceError: LocalizedError, Equatable {
        case unavailable
        case unknown

        var errorDescription: String? {
            switch self {
            case .unavailable:
                return "Хранилище воспоминаний временно недоступно."
            case .unknown:
                return "Не удалось выполнить операцию с воспоминаниями."
            }
        }
    }

    let rootURL: URL
    var memories: [Memory] = []
    var error: ServiceError?
    var delay: Duration = .zero

    private(set) var fetchCallCount = 0
    private(set) var saveCallCount = 0
    private(set) var updatePostcardCallCount = 0
    private(set) var deleteCallCount = 0
    private(set) var addMediaCallCount = 0
    private(set) var removeMediaCallCount = 0
    /// Записи добавленного медиа; тесты проверяют вызовы, мок файлы не копирует.
    private(set) var lastAddedFiles: [MediaImportFile] = []

    init(rootURL: URL = FileManager.default.temporaryDirectory) {
        self.rootURL = rootURL
    }

    func fetch() async throws -> [Memory] {
        fetchCallCount += 1
        if delay != .zero {
            try? await Task.sleep(for: delay)
        }
        if let error { throw error }
        return memories
    }

    func memory(id: Memory.ID) async throws -> Memory? {
        if let error { throw error }
        return memories.first(where: { $0.id == id })
    }

    func save(_ memory: Memory) async throws {
        saveCallCount += 1
        if let error { throw error }
        if let index = memories.firstIndex(where: { $0.id == memory.id }) {
            memories[index] = memory
        } else {
            memories.append(memory)
        }
    }

    func updatePostcard(id: Memory.ID, with update: PostcardUpdate) async throws -> PostcardUpdateResult {
        updatePostcardCallCount += 1
        if let error { throw error }
        guard let index = memories.firstIndex(where: { $0.id == id }) else {
            throw ServiceError.unknown
        }

        let previousExport = memories[index].exportedFile
        memories[index].templateID = update.templateID
        memories[index].title = update.title
        memories[index].details = update.details
        memories[index].eventDate = update.eventDate
        memories[index].exportedFile = update.exportedFile
        memories[index].postcardSettings = update.postcardSettings
        let replacedExport = previousExport.flatMap { path in
            path.isEmpty || path == update.exportedFile ? nil : path
        }
        return PostcardUpdateResult(memory: memories[index], replacedExport: replacedExport)
    }

    func delete(id: Memory.ID) async throws {
        deleteCallCount += 1
        if let error { throw error }
        memories.removeAll { $0.id == id }
    }

    func addMedia(memoryID: Memory.ID, files: [MediaImportFile]) async throws -> Memory {
        addMediaCallCount += 1
        if let error { throw error }
        guard let index = memories.firstIndex(where: { $0.id == memoryID }) else {
            throw ServiceError.unknown
        }
        lastAddedFiles = files
        var order = memories[index].timeline.map(\.id)
        var photos = memories[index].photos
        var videos = memories[index].videos
        for (offset, file) in files.enumerated() {
            let item = MemoryMediaItem(
                relativePath: "Media/\(memoryID.uuidString)/mock-\(offset).jpg",
                duration: file.isVideo ? file.duration : nil
            )
            order.append(item.id)
            if file.isVideo {
                videos.append(item)
            } else {
                photos.append(item)
            }
        }
        memories[index].mediaOrder = order
        memories[index].photos = photos
        memories[index].videos = videos
        return memories[index]
    }

    func removeMedia(memoryID: Memory.ID, mediaIDs: [UUID]) async throws -> Memory {
        removeMediaCallCount += 1
        if let error { throw error }
        guard let index = memories.firstIndex(where: { $0.id == memoryID }) else {
            throw ServiceError.unknown
        }
        let ids = Set(mediaIDs)
        memories[index].mediaOrder?.removeAll { ids.contains($0) }
        memories[index].photos.removeAll { ids.contains($0.id) }
        memories[index].videos.removeAll { ids.contains($0.id) }
        return memories[index]
    }
}
