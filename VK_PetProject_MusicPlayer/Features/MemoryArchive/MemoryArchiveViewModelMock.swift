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

    func createMemory(title: String, kind: MemoryKind) async {
        createCallCount += 1
    }

    func deleteMemory(id: Memory.ID) async {
        deleteCallCount += 1
    }
}