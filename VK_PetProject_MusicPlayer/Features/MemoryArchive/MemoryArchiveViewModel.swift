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
    @Published var filter: Memory.GenerationState?
    @Published private(set) var state: MemoryArchiveListViewState = .loading

    private let archiveService: MemoryArchiveServiceProtocol

    init(archiveService: MemoryArchiveServiceProtocol) {
        self.archiveService = archiveService
    }

    func loadMemories() async {
        state = .loading
        do {
            let memories = try await archiveService.fetch().sorted { $0.createdAt > $1.createdAt }
            state = memories.isEmpty ? .empty : .content(memories)
        } catch {
            state = .error(error.localizedDescription)
        }
    }

    func createMemory(kind: MemoryKind) async -> Memory.ID? {
        let draft = Memory.draft(kind: kind)
        do {
            try await archiveService.save(draft)
            await loadMemories()
            return draft.id
        } catch {
            state = .error(error.localizedDescription)
            return nil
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

extension Memory {
    static func draft(kind: MemoryKind, date: Date = .now) -> Memory {
        let day = date.formatted(.dateTime.day().month(.abbreviated))
        let title = switch kind {
        case .postcard: String(localized: "Открытка \(day)")
        case .video: String(localized: "Видео \(day)")
        }
        return Memory(title: title, createdAt: date, kind: kind)
    }
}
