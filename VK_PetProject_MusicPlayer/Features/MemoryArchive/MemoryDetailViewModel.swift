//
//  MemoryDetailViewModel.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation
import PhotosUI
import SwiftUI
import Combine

@MainActor
final class MemoryDetailViewModel: MemoryDetailViewModelProtocol {
    @Published private(set) var memory: Memory?
    @Published private(set) var errorMessage: String?

    private let memoryID: Memory.ID
    private let archiveService: MemoryArchiveServiceProtocol
    private let mediaLoader: MediaLoading

    var storageRootURL: URL { archiveService.rootURL }

    init(memoryID: Memory.ID, archiveService: MemoryArchiveServiceProtocol, mediaLoader: MediaLoading) {
        self.memoryID = memoryID
        self.archiveService = archiveService
        self.mediaLoader = mediaLoader
    }

    func load() async {
        do {
            memory = try await archiveService.memory(id: memoryID)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func handleMediaSelection(_ items: [PhotosPickerItem]) async {
        // Отмена выбора: пикер вернёт пустой список, загрузчик отдаст [] и
        // importMedia ничего не добавит — отдельная ветка не нужна.
        defer { mediaLoader.clearStagedFiles() }
        do {
            let loaded = try await mediaLoader.load(items: items)
            await importMedia(loaded)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func importMedia(_ loaded: [LoadedMediaItem]) async {
        guard let memory, !loaded.isEmpty else { return }
        let files = loaded.map {
            MediaImportFile(
                sourceURL: $0.fileURL,
                suggestedFilename: $0.suggestedFilename,
                isVideo: $0.isVideo,
                duration: $0.duration
            )
        }
        do {
            self.memory = try await archiveService.addMedia(memoryID: memory.id, files: files)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func removeMedia(_ item: MemoryMediaItem) async {
        guard let memory else { return }
        do {
            self.memory = try await archiveService.removeMedia(memoryID: memory.id, mediaIDs: [item.id])
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func movePhoto(from source: IndexSet, to destination: Int) async {
        await reorder { memory in
            memory.photos.move(fromOffsets: source, toOffset: destination)
        }
    }

    func moveVideo(from source: IndexSet, to destination: Int) async {
        await reorder { memory in
            memory.videos.move(fromOffsets: source, toOffset: destination)
        }
    }

    func dismissError() {
        errorMessage = nil
    }

    /// Меняет порядок локально и сохраняет manifest; файлы на диске не двигаются.
    private func reorder(_ mutate: (inout Memory) -> Void) async {
        guard var memory else { return }
        mutate(&memory)
        do {
            try await archiveService.save(memory)
            self.memory = memory
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}