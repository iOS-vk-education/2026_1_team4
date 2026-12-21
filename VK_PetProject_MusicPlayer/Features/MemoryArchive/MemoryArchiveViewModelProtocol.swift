//
//  MemoryArchiveViewModelProtocol.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation
import Combine

@MainActor
protocol MemoryArchiveViewModelProtocol: ObservableObject, AnyObject {
    var filter: Memory.GenerationState? { get set }
    var state: MemoryArchiveListViewState { get }

    func loadMemories() async
    /// Возвращает идентификатор сохранённого черновика для перехода в редактор.
    func createMemory(kind: MemoryKind) async -> Memory.ID?
    func deleteMemory(id: Memory.ID) async
}

extension MemoryArchiveViewModelProtocol {
    var visibleState: MemoryArchiveListViewState {
        guard let filter, case .content(let memories) = state else { return state }
        return .content(memories.filter { $0.generationState == filter })
    }
}
