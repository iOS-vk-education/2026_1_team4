//
//  PostcardEditorTests.swift
//  VK_PetProject_MusicPlayerTests
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation
import Testing
import SwiftUI
import UIKit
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
        try FileManager.default.createDirectory(at: url.appendingPathComponent("Media"), withIntermediateDirectories: true)
        return url
    }

    private func makeTrack(title: String, artist: String) -> Track {
        Track(title: title, artist: artist, duration: 30, artworkColor: .blue)
    }

    private func makeViewModel(
        memory: Memory,
        rootURL: URL,
        rendering: PostcardRenderingMock = PostcardRenderingMock(),
        trackLibrary: TrackLibraryServiceMock = TrackLibraryServiceMock(result: .success([])),
        videoComposer: VideoComposer = VideoComposerMock()
    ) -> PostcardEditorViewModel {
        rendering.data = makePixelImage()
        return PostcardEditorViewModel(
            memoryID: memory.id,
            archiveService: MemoryArchiveService(rootURL: rootURL),
            trackLibrary: trackLibrary,
            rendering: rendering,
            videoComposer: videoComposer
        )
    }

    @Test("Оформление сохраняется по ID фото и переносится в пресет")
    func layoutPersistence() async throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        var memory = Memory(title: "Кадры", kind: .postcard)
        let first = MemoryMediaItem(relativePath: "Media/one.jpg")
        let second = MemoryMediaItem(relativePath: "Media/two.jpg")
        memory.photos = [first, second]
        try await MemoryArchiveService(rootURL: root).save(memory)
        let editor = makeViewModel(memory: memory, rootURL: root)
        await editor.load()
        var style = PostcardLayout()
        style.photo.scale = 2
        style.card.rotation = 15
        style.border = 30
        await editor.commitLayouts([first.id: style], fallback: .init())
        let reopened = makeViewModel(memory: memory, rootURL: root)
        await reopened.load()
        #expect(reopened.renderState.layout == style)
        #expect(reopened.layout(for: second.id) == .init())
        let preset = try await reopened.makePreset(name: "Рамка")
        #expect(preset.layout == style)
    }

    @Test("Общий стиль не заменяет кадрирование другого снимка")
    func applyLayout() {
        let a = UUID(), b = UUID()
        var draft = LayoutDraft(layouts: [:], fallback: .init())
        draft[a].card.rotation = 30
        draft[a].photo.scale = 2
        draft[b].photo.scale = 3
        draft.applyStyle(from: a, to: [a, b])
        #expect(draft[b].card == draft[a].card)
        #expect(draft[b].photo.scale == 3)
        #expect(draft[a].photo.scale == 2)
        #expect(draft.fallback.photo == .init())
    }

    @Test("Некорректный поворот не ломает одновременный сдвиг и масштаб", arguments: [false, true])
    func invalidGestureValues(editingCard: Bool) {
        let previous = PhotoTransform(scale: 1.2, x: 0.1, y: -0.1, rotation: 30)
        for invalid in [Double.nan, .infinity, -.infinity] {
            var change = PhotoTransform(scale: 1.5, x: 0.2, y: invalid, rotation: invalid)
            let result = change.validated(relativeTo: previous, editingCard: editingCard)
            #expect(result == PhotoTransform(scale: 1.5, x: 0.2, y: -0.1, rotation: 30))
            change.scale = invalid
            change.x = invalid
            change.rotation = 390
            #expect(change.validated(relativeTo: previous, editingCard: editingCard) == previous)
        }
    }

    @Test("Поворот заполняет окно, а сдвиг не открывает края фотографии")
    func rotatedCrop() throws {
        var state = PostcardEditorViewModelMock().renderState
        state.photo = UIImage(data: makePixelImage())
        try #require(state.photo != nil)
        var transform = PhotoTransform()
        transform.rotation = 45
        transform.x = 20
        let result = PostcardCanvas.constrainedPhoto(transform, for: state)
        #expect(result.scale >= 1)
        #expect(abs(result.x) < 1)
        state.layout.card.rotation = 30
        #expect(PostcardCanvas.constrainedPhoto(transform, for: state) == result)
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

    @Test("экспорт PNG сохраняет фото, загруженные в архив после открытия редактора")
    func exportPreservesPhotosAddedAfterLoad() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let service = MemoryArchiveService(rootURL: rootURL)
        let memory = Memory(title: "Черновик", kind: .postcard)
        try await service.save(memory)

        // Редактор открыт и держит копию воспоминания без фото.
        let rendering = PostcardRenderingMock()
        let viewModel = makeViewModel(memory: memory, rootURL: rootURL, rendering: rendering)
        await viewModel.load()

        // Пока редактор открыт, медиа загрузилось и записалось в актуальный архив.
        let sourceURL = rootURL.appendingPathComponent("source-photo.png")
        try makePixelImage().write(to: sourceURL)
        let imported = try await service.addMedia(
            memoryID: memory.id,
            files: [MediaImportFile(sourceURL: sourceURL, suggestedFilename: "photo.png", isVideo: false)]
        )
        let photos = imported.photos
        #expect(photos.count == 1)
        #expect(viewModel.memory?.photos.isEmpty == true)

        viewModel.titleChanged("С фото")
        viewModel.captionChanged("Подпись")
        await viewModel.exportPostcard()

        #expect(viewModel.errorMessage == nil)
        let exportedPath = try #require(viewModel.exportedFileRelativePath)
        let saved = try #require(try await service.memory(id: memory.id))
        #expect(saved.photos == photos)
        #expect(saved.exportedFile == exportedPath)
        #expect(saved.title == "С фото")
        #expect(saved.details == "Подпись")
        #expect(saved.templateID == viewModel.template.id)
        #expect(viewModel.memory?.photos == photos)
        #expect(FileManager.default.fileExists(atPath: rootURL.appendingPathComponent(exportedPath).path))
    }

    // MARK: - Видео-открытка

    private func makePixelImage() -> Data {
        Data(
            base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="
        )!
    }

    private func makeSolidImage(_ color: UIColor) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4), format: format).image { context in
            color.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }.pngData()!
    }

    @Test("generateVideo собирает сцену на каждое фото и сохраняет mp4")
    func generateVideoWithPhotos() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let service = MemoryArchiveService(rootURL: rootURL)

        let imageData = makePixelImage()
        for name in ["p1.jpg", "p2.jpg"] {
            try imageData.write(
                to: rootURL.appendingPathComponent("Media/\(name)")
            )
        }
        try Data("audio".utf8).write(to: rootURL.appendingPathComponent("Media/song.m4a"))

        let memory = Memory(
            title: "Видео-открытка",
            photos: [
                MemoryMediaItem(id: UUID(), relativePath: "Media/p1.jpg"),
                MemoryMediaItem(id: UUID(), relativePath: "Media/p2.jpg"),
            ],
            music: MemoryMusic.remote(
                trackID: 1,
                title: "Композиция",
                artistName: "Исполнитель",
                artworkURL: nil,
                pageURL: nil,
                audioFileRelativePath: "Media/song.m4a"
            ),
            kind: .postcard
        )
        try await service.save(memory)

        let composer = VideoComposerMock()
        let viewModel = makeViewModel(
            memory: memory,
            rootURL: rootURL,
            videoComposer: composer
        )
        await viewModel.load()
        await viewModel.generateVideo()

        #expect(composer.calls.count == 1)
        let call = composer.calls.first
        #expect(call?.sceneCount == 2)
        #expect(call?.musicFileURL == rootURL.appendingPathComponent("Media/song.m4a"))
        #expect(call?.secondsPerScene == 3)
        #expect(viewModel.generatedVideoRelativePath?.hasSuffix(".mp4") == true)
        #expect(viewModel.generatedVideoFileURL != nil)
        #expect(viewModel.isGeneratingVideo == false)
        #expect(viewModel.errorMessage == nil)
    }

    @Test("генерация видео загружает кадры отдельно и не меняет выбранное фото в редакторе")
    func videoGenerationKeepsSelectedPhoto() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let service = MemoryArchiveService(rootURL: rootURL)
        let first = MemoryMediaItem(relativePath: "Media/first.png")
        let second = MemoryMediaItem(relativePath: "Media/second.png")
        try makeSolidImage(.red).write(to: rootURL.appendingPathComponent(first.relativePath))
        try makeSolidImage(.blue).write(to: rootURL.appendingPathComponent(second.relativePath))
        let memory = Memory(title: "Два фото", photos: [first, second], kind: .postcard)
        try await service.save(memory)

        let rendering = PostcardRenderingMock()
        let composer = VideoComposerMock()
        let editor = makeViewModel(
            memory: memory, rootURL: rootURL, rendering: rendering, videoComposer: composer
        )
        await editor.load()
        #expect(editor.photoItem?.id == first.id)
        let selectedImage = try #require(editor.photoImage)

        var observedSelections: [UUID?] = []
        rendering.onRender = { state in
            observedSelections.append(editor.photoItem?.id)
            #expect(state.photo != nil)
        }
        await editor.generateVideo()

        #expect(editor.errorMessage == nil)
        #expect(composer.calls.count == 1)
        #expect(rendering.renderCallCount == 2)
        // Во время рендера обеих сцен в редакторе по-прежнему выбрано первое фото.
        #expect(observedSelections == [first.id, first.id])
        let frameImages = rendering.states.compactMap(\.photo)
        #expect(frameImages.count == 2)
        // Кадры загружены отдельными экземплярами: первый совпадает с выбранным фото,
        // второй — другое изображение из второго файла.
        #expect(frameImages[0].pngData() == selectedImage.pngData())
        #expect(frameImages[1].pngData() != selectedImage.pngData())
        #expect(editor.photoItem?.id == first.id)
        #expect(editor.photoImage === selectedImage)

        // Последующий экспорт PNG рисует и сохраняет именно выбранное первое фото.
        rendering.onRender = nil
        await editor.exportPostcard()
        #expect(editor.errorMessage == nil)
        #expect(rendering.lastState?.photo === selectedImage)
        let saved = try #require(try await service.memory(id: memory.id))
        #expect(saved.postcardSettings?.photoID == first.id)
        #expect(saved.photos == [first, second])
    }

    @Test func failedRegenerationPreservesPreviousExport() async throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let service = MemoryArchiveService(rootURL: root)
        let memory = Memory(title: "A", kind: .video)
        try await service.save(memory)
        let composer = VideoComposerMock()
        let editor = makeViewModel(memory: memory, rootURL: root, videoComposer: composer)
        await editor.load()
        await editor.generateVideo()
        let video = try #require(editor.memory?.shareURL(in: root))
        composer.error = .exportFailed("Ошибка")
        await editor.generateVideo()
        let saved = try await service.memory(id: memory.id)
        #expect(editor.errorMessage != nil)
        #expect(saved?.shareURL(in: root) == video)
    }

    @Test func videoReplacesPNGAndRestoresSettings() async throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let service = MemoryArchiveService(rootURL: root)
        let memory = Memory(title: "A", kind: .video)
        try await service.save(memory)
        let editor = makeViewModel(memory: memory, rootURL: root)
        await editor.load()
        await editor.exportPostcard()
        let png = try #require(editor.memory?.shareURL(in: root))
        editor.selectAspectRatio(.portrait)
        editor.selectFont(.serif)
        editor.selectPlacement(.top)
        editor.selectTextColor(.blue)
        editor.captionChanged("Summer")
        await editor.generateVideo()
        let reopened = makeViewModel(memory: memory, rootURL: root)
        await reopened.load()
        let saved = try #require(reopened.memory)
        #expect(saved.generationState == .ready)
        #expect(saved.shareURL(in: root)?.pathExtension == "mp4")
        #expect(!FileManager.default.fileExists(atPath: png.path))
        #expect(reopened.caption == "Summer")
        #expect(reopened.aspectRatio == .portrait)
        #expect(reopened.fontChoice == .serif)
        #expect(reopened.placement == .top)
        #expect(reopened.textColor == .blue)
    }

    @Test("generateVideo без фото и музыки делает одну тихую сцену")
    func generateVideoWithoutPhotosAndMusic() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let service = MemoryArchiveService(rootURL: rootURL)
        let memory = Memory(title: "Тихое видео", kind: .postcard)
        try await service.save(memory)

        let composer = VideoComposerMock()
        let viewModel = makeViewModel(
            memory: memory,
            rootURL: rootURL,
            videoComposer: composer
        )
        await viewModel.load()
        await viewModel.generateVideo()

        let call = composer.calls.first
        #expect(call?.sceneCount == 1)
        #expect(call?.musicFileURL == nil)
        #expect(viewModel.errorMessage == nil)
    }

    @Test("generateVideo использует файл локального трека")
    func generateVideoWithLocalTrack() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let service = MemoryArchiveService(rootURL: rootURL)

        let track = Track(title: "Локальный", artist: "Кто-то", duration: 30, artworkColor: .blue)
        let trackFile = rootURL.appendingPathComponent("Media/local.m4a")
        try Data("audio".utf8).write(to: trackFile)

        let memory = Memory(
            title: "Локальная музыка",
            music: .local(trackID: track.id),
            kind: .postcard
        )
        try await service.save(memory)

        let trackLibrary = TrackLibraryServiceMock(result: .success([track]))
        trackLibrary.fileURLs[track.id] = trackFile
        let composer = VideoComposerMock()
        let viewModel = makeViewModel(
            memory: memory,
            rootURL: rootURL,
            trackLibrary: trackLibrary,
            videoComposer: composer
        )
        await viewModel.load()
        await viewModel.generateVideo()

        let call = composer.calls.first
        #expect(call?.musicFileURL == trackFile)
        #expect(viewModel.errorMessage == nil)
    }

    @Test("ошибка компоновки показывает сообщение")
    func generateVideoError() async throws {
        let rootURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let service = MemoryArchiveService(rootURL: rootURL)
        let memory = Memory(title: "Тест", kind: .postcard)
        try await service.save(memory)

        let composer = VideoComposerMock()
        composer.error = .exportFailed("нет места")
        let viewModel = makeViewModel(
            memory: memory,
            rootURL: rootURL,
            videoComposer: composer
        )
        await viewModel.load()
        await viewModel.generateVideo()

        #expect(viewModel.errorMessage?.contains("нет места") == true)
        #expect(viewModel.generatedVideoRelativePath == nil)
        #expect(viewModel.isGeneratingVideo == false)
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
