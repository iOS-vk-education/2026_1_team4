//
//  MemoryArchiveViewModelMock.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation
import Combine

@MainActor
final class MemoryArchiveViewModelMock: MemoryArchiveViewModelProtocol {
    @Published var filter: Memory.GenerationState?
    @Published private(set) var state: MemoryArchiveListViewState

    private(set) var loadCallCount = 0
    private(set) var createCallCount = 0
    private(set) var deleteCallCount = 0

    init(state: MemoryArchiveListViewState = .content([
        Memory(title: "Летние каникулы", kind: .postcard),
        Memory(title: "Первый снег", kind: .video)
    ])) {
        self.state = state
    }

    func loadMemories() async {
        loadCallCount += 1
    }

    func createMemory(kind: MemoryKind) async -> Memory.ID? {
        createCallCount += 1
        let draft = Memory.draft(kind: kind)
        if case .content(let memories) = state {
            state = .content([draft] + memories)
        } else {
            state = .content([draft])
        }
        return draft.id
    }

    func deleteMemory(id: Memory.ID) async {
        deleteCallCount += 1
        guard case .content(let memories) = state else { return }
        let remaining = memories.filter { $0.id != id }
        state = remaining.isEmpty ? .empty : .content(remaining)
    }
}