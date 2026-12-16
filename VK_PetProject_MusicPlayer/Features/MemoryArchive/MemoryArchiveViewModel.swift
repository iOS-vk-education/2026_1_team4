//
//  MemoryArchiveViewModel.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation
import Combine

@MainActor
final class MemoryArchiveViewModel: MemoryArchiveViewModelProtocol {
    @Published private(set) var state: MemoryArchiveListViewState = .loading

    private let archiveService: MemoryArchiveServiceProtocol

    init(archiveService: MemoryArchiveServiceProtocol) {
        self.archiveService = archiveService
    }

    func loadMemories() async {
        state = .loading
        do {
            let memories = try await archiveService.fetch()
            state = memories.isEmpty ? .empty : .content(memories)
        } catch {
            state = .error(error.localizedDescription)
        }
    }

    func createMemory(title: String, kind: MemoryKind) async {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return }
        do {
            try await archiveService.save(Memory(title: trimmedTitle, kind: kind))
            await loadMemories()
        } catch {
            state = .error(error.localizedDescription)
        }
    }

    func deleteMemory(id: Memory.ID) async {
        do {
            try await archiveService.delete(id: id)
            await loadMemories()
        } catch {
            state = .error(error.localizedDescription)
        }
    }
}