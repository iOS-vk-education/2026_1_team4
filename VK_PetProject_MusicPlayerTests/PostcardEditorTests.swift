//
//  PostcardEditorTests.swift
//  VK_PetProject_MusicPlayerTests
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation
import Testing
import SwiftUI
@testable import VK_PetProject_MusicPlayer

// MARK: - Шаблоны и холст

@MainActor
@Suite("PostcardTemplate и холст")
struct PostcardTemplateTests {
    @Test("каталог шаблонов непустой, идентификаторы уникальны")
    func catalogHasUniqueIDs() {
        let templates = PostcardTemplates.all
        #expect(!templates.isEmpty)
        #expect(Set(templates.map(\.id)).count == templates.count)
    }

    @Test("неизвестный идентификатор шаблона даёт плейсхолдер polaroid")
    func unknownTemplateFallsBackToPolaroid() {
        #expect(PostcardTemplates.template(id: "no-such-id") == .polaroid)
        #expect(PostcardTemplates.template(id: nil) == .polaroid)
    }

    @Test("размеры холста соответствуют формату")
    func canvasSizesMatchAspectRatio() {
        #expect(PostcardCanvas.canvasSize(aspectRatio: .square) == CGSize(width: 1080, height: 1080))
        #expect(PostcardCanvas.canvasSize(aspectRatio: .portrait) == CGSize(width: 1080, height: 1350))
        #expect(PostcardCanvas.canvasSize(aspectRatio: .landscape) == CGSize(width: 1080, height: 720))
    }
}

// MARK: - Редактор

@MainActor
@Suite("PostcardEditorViewModel")
struct PostcardEditorViewModelTests {
    // MARK: Helpers

    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("PostcardEditorTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func makeTrack(title: String, artist: String) -> Track {
        Track(title: title, artist: artist, duration: 30, artworkColor: .blue)
    }

    private func makeViewModel(
        memory: Memory,
        rootURL: URL,
        rendering: PostcardRenderingMock = PostcardRenderingMock(),
        trackLibrary: TrackLibraryServiceMock = TrackLibraryServiceMock(result: .success([]))
    ) -> PostcardEditorViewModel {
        PostcardEditorViewModel(
            memoryID: memory.id,
            archiveService: MemoryArchiveService(rootURL: rootURL),
            trackLibrary: trackLibrary,
            rendering: rendering
        )
    }

    // MARK: Загрузка

    @Test("load заполняет состояние из воспоминания")
    func loadFillsStateFromMemory() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let service = MemoryArchiveService(rootURL: rootURL)
        let eventDate = Date(timeIntervalSince1970: 1_765_497_600) // 12.12.2026 00:00 UTC
        let memory = Memory(
            title: "Летний день",
            details: "Прогулка у реки",
            eventDate: eventDate,
            kind: .postcard,
            templateID: "retro"
        )
        try await service.save(memory)

        let viewModel = makeViewModel(memory: memory, rootURL: rootURL)
        await viewModel.load()

        #expect(viewModel.memory == memory)
        #expect(viewModel.template.id == "retro")
        #expect(viewModel.title == "Летний день")
        #expect(viewModel.caption == "Прогулка у реки")
        #expect(viewModel.eventDate == eventDate)
        #expect(viewModel.errorMessage == nil)
    }

    @Test("дата в renderState форматируется по-русски")
    func renderStateFormatsDateInRussian() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let service = MemoryArchiveService(rootURL: rootURL)
        var components = DateComponents()
        components.year = 2026
        components.month = 12
        components.day = 12
        components.hour = 12
        components.timeZone = TimeZone(identifier: "Europe/Moscow")
        let eventDate = Calendar(identifier: .gregorian).date(from: components)!
        let memory = Memory(title: "Тест", eventDate: eventDate, kind: .postcard)
        try await service.save(memory)

        let viewModel = makeViewModel(memory: memory, rootURL: rootURL)
        await viewModel.load()

        #expect(viewModel.renderState.dateText == "12 декабря 2026")
    }

    // MARK: Выбор шаблона и формата

    @Test("выбор шаблона применяет его типографику по умолчанию")
    func selectTemplateAppliesDefaults() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let service = MemoryArchiveService(rootURL: rootURL)
        let memory = Memory(title: "Тест", kind: .postcard)
        try await service.save(memory)
        let viewModel = makeViewModel(memory: memory, rootURL: rootURL)
        await viewModel.load()

        viewModel.selectTemplate(.retro)
        #expect(viewModel.template.id == "retro")
        #expect(viewModel.fontChoice == .serif)
        #expect(viewModel.placement == .top)

        viewModel.selectTemplate(.minimal)
        #expect(viewModel.fontChoice == .system)
        #expect(viewModel.placement == .bottom)
    }

    @Test("выбор формата меняет размер холста")
    func selectAspectRatioChangesCanvas() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let service = MemoryArchiveService(rootURL: rootURL)
        let memory = Memory(title: "Тест", kind: .postcard)
        try await service.save(memory)
        let viewModel = makeViewModel(memory: memory, rootURL: rootURL)
        await viewModel.load()

        viewModel.selectAspectRatio(.portrait)
        #expect(viewModel.canvasSize == CGSize(width: 1080, height: 1350))
    }

    @Test("photoFileURL склеивает корень архива и относительный путь")
    func photoFileURLJoinsPaths() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let service = MemoryArchiveService(rootURL: rootURL)
        let memory = Memory(title: "Тест", kind: .postcard)
        try await service.save(memory)
        let viewModel = makeViewModel(memory: memory, rootURL: rootURL)

        let item = MemoryMediaItem(relativePath: "Media/\(memory.id.uuidString)/photo.jpg")
        let fileURL = viewModel.photoFileURL(item)
        #expect(fileURL == rootURL.appendingPathComponent(item.relativePath))
    }

    // MARK: Музыка

    @Test("музыка из iTunes отображается как строка title — artist")
    func remoteMusicLine() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let service = MemoryArchiveService(rootURL: rootURL)
        let memory = Memory(
            title: "Тест",
            music: .remote(
                trackID: 123,
                title: "Композиция",
                artistName: "Исполнитель",
                artworkURL: nil,
                pageURL: nil,
                audioFileRelativePath: nil
            ),
            kind: .postcard
        )
        try await service.save(memory)
        let viewModel = makeViewModel(memory: memory, rootURL: rootURL)
        await viewModel.load()

        #expect(viewModel.musicLine == "Композиция — Исполнитель")
    }

    @Test("локальная музыка разрешается через библиотеку треков")
    func localMusicLineResolvesThroughLibrary() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let service = MemoryArchiveService(rootURL: rootURL)
        let track = makeTrack(title: "Песня", artist: "Группа")
        let memory = Memory(title: "Тест", music: .local(trackID: track.id), kind: .postcard)
        try await service.save(memory)
        let viewModel = makeViewModel(
            memory: memory,
            rootURL: rootURL,
            trackLibrary: TrackLibraryServiceMock(result: .success([track]))
        )
        await viewModel.load()

        #expect(viewModel.musicLine == "Песня — Группа")
    }

    // MARK: Экспорт

    @Test("экспорт пишет PNG, обновляет манифест и удаляет старый файл")
    func exportWritesFileAndUpdatesManifest() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let service = MemoryArchiveService(rootURL: rootURL)
        let oldExportPath = "Export/\(UUID().uuidString)/old.png"
        let oldExportURL = rootURL.appendingPathComponent(oldExportPath)
        try FileManager.default.createDirectory(
            at: oldExportURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data("old".utf8).write(to: oldExportURL)

        let memory = Memory(title: "Тест", kind: .postcard, exportedFile: oldExportPath)
        try await service.save(memory)

        let rendering = PostcardRenderingMock()
        let viewModel = makeViewModel(memory: memory, rootURL: rootURL, rendering: rendering)
        await viewModel.load()

        viewModel.titleChanged("Новое название")
        viewModel.selectTemplate(.minimal)
        await viewModel.exportPostcard()

        #expect(viewModel.errorMessage == nil)
        #expect(rendering.renderCallCount == 1)
        #expect(rendering.lastState?.template.id == "minimal")
        #expect(rendering.lastState?.title == "Новое название")

        let exportedPath = try #require(viewModel.exportedFileRelativePath)
        let exportedURL = rootURL.appendingPathComponent(exportedPath)
        #expect(FileManager.default.fileExists(atPath: exportedURL.path))
        #expect(try Data(contentsOf: exportedURL) == rendering.data)

        // Старый экспорт удалён, манифест обновлён.
        #expect(!FileManager.default.fileExists(atPath: oldExportURL.path))
        let saved = try await service.memory(id: memory.id)
        #expect(saved?.exportedFile == exportedPath)
        #expect(saved?.templateID == "minimal")
        #expect(saved?.title == "Новое название")
    }

    @Test("ошибка рендера показывает сообщение и не пишет файл")
    func exportErrorShowsMessage() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let service = MemoryArchiveService(rootURL: rootURL)
        let memory = Memory(title: "Тест", kind: .postcard)
        try await service.save(memory)

        let rendering = PostcardRenderingMock()
        rendering.error = .renderingFailed
        let viewModel = makeViewModel(memory: memory, rootURL: rootURL, rendering: rendering)
        await viewModel.load()

        await viewModel.exportPostcard()

        #expect(viewModel.errorMessage == PostcardExportError.renderingFailed.errorDescription)
        #expect(viewModel.exportedFileRelativePath == nil)
        let saved = try await service.memory(id: memory.id)
        #expect(saved?.exportedFile == nil)
    }
}

// MARK: - Мок

@MainActor
@Suite("PostcardEditorViewModelMock")
struct PostcardEditorViewModelMockTests {
    @Test("экспорт мока считает вызовы и задаёт путь файла")
    func mockExportIncrementsCallCount() async {
        let viewModel = PostcardEditorViewModelMock()
        await viewModel.exportPostcard()
        await viewModel.exportPostcard()

        #expect(viewModel.exportCallCount == 2)
        #expect(viewModel.exportedFileRelativePath == "Export/mock/postcard.png")
        #expect(viewModel.errorMessage == nil)
    }

    @Test("ошибка мока показывает сообщение")
    func mockExportError() async {
        let viewModel = PostcardEditorViewModelMock()
        viewModel.exportError = .writeFailed("диск переполнен")
        await viewModel.exportPostcard()

        #expect(viewModel.errorMessage == PostcardExportError.writeFailed("диск переполнен").errorDescription)
    }

    @Test("текст и шаблон обновляются через методы")
    func mockEditsPropagate() async {
        let viewModel = PostcardEditorViewModelMock()
        viewModel.titleChanged("Заголовок")
        viewModel.captionChanged("Подпись")
        viewModel.selectTemplate(.retro)
        viewModel.selectAspectRatio(.landscape)

        #expect(viewModel.title == "Заголовок")
        #expect(viewModel.caption == "Подпись")
        #expect(viewModel.template.id == "retro")
        #expect(viewModel.aspectRatio == .landscape)
        #expect(viewModel.canvasSize == CGSize(width: 1080, height: 720))
    }
}