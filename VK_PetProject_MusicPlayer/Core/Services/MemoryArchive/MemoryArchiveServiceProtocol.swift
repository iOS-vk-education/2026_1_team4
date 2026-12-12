//
//  MemoryArchiveServiceProtocol.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation

/// Хранилище воспоминаний: метаданные — в JSON-манифесте,
/// медиа и экспортированные результаты — отдельными файлами.
@MainActor
protocol MemoryArchiveServiceProtocol {
    /// Все воспоминания архива в порядке добавления.
    func fetch() async throws -> [Memory]

    /// Одно воспоминание по идентификатору; nil, если не найдено.
    func memory(id: Memory.ID) async throws -> Memory?

    /// Создаёт новое воспоминание или обновляет существующее (по идентификатору).
    func save(_ memory: Memory) async throws

    /// Удаляет воспоминание из манифеста и его связанные файлы (медиа и экспорт).
    func delete(id: Memory.ID) async throws
}