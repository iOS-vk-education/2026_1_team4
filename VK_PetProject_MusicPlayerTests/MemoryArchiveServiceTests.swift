//
//  MemoryArchiveServiceTests.swift
//  VK_PetProject_MusicPlayerTests
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation
import Testing
@testable import VK_PetProject_MusicPlayer

@MainActor
@Suite("MemoryArchiveService")
struct MemoryArchiveServiceTests {
    // MARK: - Сохранение и загрузка

    @Test("без манифеста загрузка возвращает пустой список")
    func fetchWithoutManifestReturnsEmpty() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let service = MemoryArchiveService(rootURL: rootURL)

        let memories = try await service.fetch()
        #expect(memories.isEmpty)
    }

    @Test("сохранение записывает манифест, воспоминание загружается")
    func saveWritesManifest() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let service = MemoryArchiveService(rootURL: rootURL)
        let memory = Memory(title: "Лето 2026", kind: .postcard)

        try await service.save(memory)

        let manifestURL = rootURL.appendingPathComponent("memories.json")
        #expect(FileManager.default.fileExists(atPath: manifestURL.path))

        let memories = try await service.fetch()
        #expect(memories == [memory])
    }

    @Test("загрузка всех воспоминаний возвращает их в порядке добавления")
    func fetchReturnsAllInInsertionOrder() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let service = MemoryArchiveService(rootURL: rootURL)
        let first = Memory(title: "Первое", kind: .postcard)
        let second = Memory(title: "Второе", kind: .video)

        try await service.save(first)
        try await service.save(second)

        let memories = try await service.fetch()
        #expect(memories == [first, second])
    }

    @Test("загрузка одного воспоминания по ID; неизвестный ID — nil")
    func fetchByID() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let service = MemoryArchiveService(rootURL: rootURL)
        let memory = Memory(title: "Лето 2026", kind: .video)
        try await service.save(memory)
        try await service.save(Memory(title: "Другое", kind: .postcard))

        let loaded = try await service.memory(id: memory.id)
        #expect(loaded == memory)

        let unknown = try await service.memory(id: UUID())
        #expect(unknown == nil)
    }

    @Test("обновление заменяет воспоминание по идентификатору")
    func updateReplacesMemory() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let service = MemoryArchiveService(rootURL: rootURL)
        var memory = Memory(title: "Черновик", kind: .postcard)
        try await service.save(memory)

        memory.title = "Готово"
        memory.exportedFile = "Export/\(memory.id.uuidString)/postcard.png"
        try await service.save(memory)

        let memories = try await service.fetch()
        #expect(memories.count == 1)
        #expect(memories.first?.title == "Готово")
        #expect(memories.first?.exportedFile == "Export/\(memory.id.uuidString)/postcard.png")
    }

    @Test("данные восстанавливаются новым экземпляром сервиса")
    func dataRestoredByNewServiceInstance() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let mediaID = UUID()
        let memory = Memory(
            title: "Отпуск",
            details: "Море и музыка",
            eventDate: Date(timeIntervalSince1970: 1_750_000_000),
            photos: [MemoryMediaItem(relativePath: "Media/\(mediaID.uuidString)/photo.jpg")],
            videos: [MemoryMediaItem(relativePath: "Media/\(mediaID.uuidString)/clip.mov", duration: 12.5)],
            music: .local(trackID: UUID()),
            kind: .video,
            templateID: "sunset",
            exportedFile: "Export/\(mediaID.uuidString)/memory.mp4",
            textLayers: [MemoryTextLayer(text: "Лето", startTime: 0, endTime: 3)]
        )
        try await MemoryArchiveService(rootURL: rootURL).save(memory)

        // «Перезапуск приложения»: другой экземпляр сервиса читает тот же каталог.
        let memories = try await MemoryArchiveService(rootURL: rootURL).fetch()
        #expect(memories == [memory])
    }

    // MARK: - Обновление открытки

    @Test("обновление открытки меняет только её поля, сохраняя актуальные медиа и музыку")
    func updatePostcardKeepMediaAndMusic() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let service = MemoryArchiveService(rootURL: rootURL)
        let photo = MemoryMediaItem(relativePath: "Media/\(UUID().uuidString)/photo.jpg")
        let clip = MemoryMediaItem(relativePath: "Media/\(UUID().uuidString)/clip.mov", duration: 8)
        let other = Memory(title: "Другое воспоминание", kind: .postcard)
        var memory = Memory(
            title: "Черновик",
            details: "Старая подпись",
            eventDate: Date(timeIntervalSince1970: 1_750_000_000),
            photos: [photo],
            videos: [clip],
            music: .local(trackID: UUID()),
            kind: .postcard,
            templateID: "polaroid",
            exportedFile: "Export/old.png",
            textLayers: [MemoryTextLayer(text: "Лето")]
        )
        memory.postcardSettings = PostcardSettings(
            aspectRatio: .square, font: .system, placement: .bottom, color: .dark,
            photoID: photo.id, texture: nil
        )
        try await service.save(memory)
        try await service.save(other)

        let newDate = Date(timeIntervalSince1970: 1_760_000_000)
        let newSettings = PostcardSettings(
            aspectRatio: .portrait, font: .serif, placement: .top, color: .blue,
            photoID: photo.id, texture: .stripes
        )
        let update = PostcardUpdate(
            templateID: "retro",
            title: "Готово",
            details: "Новая подпись",
            eventDate: newDate,
            exportedFile: "Export/new.png",
            postcardSettings: newSettings
        )

        let result = try await service.updatePostcard(id: memory.id, with: update)

        var expected = memory
        expected.templateID = "retro"
        expected.title = "Готово"
        expected.details = "Новая подпись"
        expected.eventDate = newDate
        expected.exportedFile = "Export/new.png"
        expected.postcardSettings = newSettings
        #expect(result == PostcardUpdateResult(memory: expected, replacedExport: "Export/old.png"))
        // Фото, видео, музыка, текстовые слои и соседние записи остались нетронутыми.
        #expect(expected.photos == [photo])
        #expect(expected.videos == [clip])
        #expect(expected.music != nil)
        #expect(try await service.fetch() == [expected, other])
    }

    @Test("обновление открытки у отсутствующего воспоминания не создаёт новую запись")
    func updatePostcardUnknownMemoryThrows() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let service = MemoryArchiveService(rootURL: rootURL)
        let update = PostcardUpdate(
            templateID: "polaroid", title: "Новое", details: "", eventDate: nil,
            exportedFile: "Export/new.png", postcardSettings: nil
        )

        await #expect(throws: MemoryArchiveService.ServiceError.self) {
            _ = try await service.updatePostcard(id: UUID(), with: update)
        }
        #expect(try await service.fetch().isEmpty)
    }

    // MARK: - Удаление

    @Test("удаление убирает воспоминание и связанные файлы, чужие файлы не трогает")
    func deleteRemovesMemoryAndRelatedFiles() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let service = MemoryArchiveService(rootURL: rootURL)
        let doomed = Memory(title: "Удалить", kind: .video)
        let kept = Memory(title: "Оставить", kind: .postcard)
        try await service.save(doomed)
        try await service.save(kept)

        try writeDummyFile(relativePath: "Media/\(doomed.id.uuidString)/photo.jpg", rootURL: rootURL)
        try writeDummyFile(relativePath: "Export/\(doomed.id.uuidString)/memory.mp4", rootURL: rootURL)
        try writeDummyFile(relativePath: "Media/\(kept.id.uuidString)/photo.jpg", rootURL: rootURL)

        try await service.delete(id: doomed.id)

        let memories = try await service.fetch()
        #expect(memories == [kept])
        #expect(!FileManager.default.fileExists(atPath: rootURL.appendingPathComponent("Media/\(doomed.id.uuidString)").path))
        #expect(!FileManager.default.fileExists(atPath: rootURL.appendingPathComponent("Export/\(doomed.id.uuidString)").path))
        #expect(FileManager.default.fileExists(atPath: rootURL.appendingPathComponent("Media/\(kept.id.uuidString)/photo.jpg").path))

        // Удаление неизвестного воспоминания — не ошибка.
        try await service.delete(id: UUID())
        let afterUnknownDelete = try await service.fetch()
        #expect(afterUnknownDelete == [kept])
    }

    // MARK: - Ошибки

    @Test("повреждённый манифест: загрузка сообщает об ошибке и не уничтожает данные")
    func corruptedManifestFetchFailsSafely() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let service = MemoryArchiveService(rootURL: rootURL)
        try await service.save(Memory(title: "Лето", kind: .postcard))

        // Имитация повреждения манифеста.
        let manifestURL = rootURL.appendingPathComponent("memories.json")
        let garbage = Data("это не json".utf8)
        try garbage.write(to: manifestURL)

        await #expect(throws: MemoryArchiveService.ServiceError.self) {
            _ = try await service.fetch()
        }
        // Сервис не перезаписал повреждённый файл: данные не потеряны.
        let content = try Data(contentsOf: manifestURL)
        #expect(content == garbage)
    }

    @Test("повреждённый манифест: обновление отклоняется, данные не перезаписываются")
    func corruptedManifestRejectsUpdate() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let service = MemoryArchiveService(rootURL: rootURL)
        try await service.save(Memory(title: "Лето", kind: .postcard))

        let manifestURL = rootURL.appendingPathComponent("memories.json")
        let garbage = Data("{битый json".utf8)
        try garbage.write(to: manifestURL)

        await #expect(throws: MemoryArchiveService.ServiceError.self) {
            try await service.save(Memory(title: "Новое", kind: .video))
        }
        let content = try Data(contentsOf: manifestURL)
        #expect(content == garbage)
    }

    @Test("недоступный для чтения манифест: ошибка доступа к хранилищу")
    func unreadableManifestThrowsStorageError() async throws {
        let rootURL = try makeTemporaryDirectory()
        let manifestURL = rootURL.appendingPathComponent("memories.json")
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: manifestURL.path)
            try? FileManager.default.removeItem(at: rootURL)
        }
        let service = MemoryArchiveService(rootURL: rootURL)
        try await service.save(Memory(title: "Лето", kind: .postcard))

        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: manifestURL.path)

        await #expect(throws: MemoryArchiveService.ServiceError.self) {
            _ = try await service.fetch()
        }
    }

    @Test("ошибка записи не теряет ранее сохранённые воспоминания")
    func writeFailureKeepsExistingMemories() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: rootURL.path)
            try? FileManager.default.removeItem(at: rootURL)
        }
        let service = MemoryArchiveService(rootURL: rootURL)
        let memory = Memory(title: "Лето", kind: .postcard)
        try await service.save(memory)

        // Каталог только для чтения: запись манифеста завершится ошибкой.
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: rootURL.path)
        await #expect(throws: MemoryArchiveService.ServiceError.self) {
            try await service.save(Memory(title: "Новое", kind: .video))
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: rootURL.path)

        let memories = try await service.fetch()
        #expect(memories == [memory])
    }

    @Test("отсутствующие связанные файлы не ломают загрузку и удаление")
    func missingRelatedFilesAreTolerated() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let service = MemoryArchiveService(rootURL: rootURL)
        let memory = Memory(title: "Лето", kind: .video)
        var withMedia = memory
        withMedia.photos = [MemoryMediaItem(relativePath: "Media/\(memory.id.uuidString)/photo.jpg")]
        withMedia.videos = [MemoryMediaItem(relativePath: "Media/\(memory.id.uuidString)/clip.mov", duration: 5)]
        withMedia.exportedFile = "Export/\(memory.id.uuidString)/memory.mp4"
        try await service.save(withMedia)

        // Файлы на диске отсутствуют (как после внешнего удаления) — метаданные остаются.
        let memories = try await service.fetch()
        #expect(memories == [withMedia])

        try await service.delete(id: memory.id)
        let afterDelete = try await service.fetch()
        #expect(afterDelete.isEmpty)
    }

    // MARK: - Helper

    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("PulseMemoryArchiveTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func writeDummyFile(relativePath: String, rootURL: URL) throws {
        let url = rootURL.appendingPathComponent(relativePath)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("dummy".utf8).write(to: url)
    }
}
