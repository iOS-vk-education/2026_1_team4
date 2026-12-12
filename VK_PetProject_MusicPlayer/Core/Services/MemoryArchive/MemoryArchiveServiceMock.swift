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

    var memories: [Memory] = []
    var error: ServiceError?
    var delay: Duration = .zero

    private(set) var fetchCallCount = 0
    private(set) var saveCallCount = 0
    private(set) var deleteCallCount = 0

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

    func delete(id: Memory.ID) async throws {
        deleteCallCount += 1
        if let error { throw error }
        memories.removeAll { $0.id == id }
    }
}