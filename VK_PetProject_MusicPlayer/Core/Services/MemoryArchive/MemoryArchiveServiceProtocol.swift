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
    /// Корень хранилища — для вычисления абсолютных путей из относительных в модели.
    var rootURL: URL { get }

    /// Все воспоминания архива в порядке добавления.
    func fetch() async throws -> [Memory]

    /// Одно воспоминание по идентификатору; nil, если не найдено.
    func memory(id: Memory.ID) async throws -> Memory?

    /// Создаёт новое воспоминание или обновляет существующее (по идентификатору).
    func save(_ memory: Memory) async throws

    /// Атомарно обновляет у актуальной записи только поля открытки.
    /// Медиа, музыка, видео и порядок кадров остаются такими, какие сейчас в хранилище.
    /// - Returns: обновлённое воспоминание и путь заменённого экспорта, если он был.
    func updatePostcard(id: Memory.ID, with update: PostcardUpdate) async throws -> PostcardUpdateResult

    /// Удаляет воспоминание из манифеста и его связанные файлы (медиа и экспорт).
    func delete(id: Memory.ID) async throws

    /// Копирует выбранные медиа в директорию воспоминания `Media/<id>/`,
    /// обновляет запись и возвращает обновлённое воспоминание.
    /// Порядок файлов в списке сохраняется.
    func addMedia(memoryID: Memory.ID, files: [MediaImportFile]) async throws -> Memory

    /// Удаляет медиа с указанными идентификаторами из записи воспоминания
    /// и его файлы; возвращает обновлённое воспоминание.
    func removeMedia(memoryID: Memory.ID, mediaIDs: [UUID]) async throws -> Memory
}
