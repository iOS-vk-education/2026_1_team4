//
//  MemoryArchiveMediaTests.swift
//  VK_PetProject_MusicPlayerTests
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Testing
import Foundation
import PhotosUI
import SwiftUI
import UIKit
@testable import VK_PetProject_MusicPlayer

// MARK: - Хранилище: импорт медиа

@MainActor
@Suite("MemoryArchiveService media")
struct MemoryArchiveServiceMediaTests {
    private let rootURL: URL

    init() throws {
        rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("PulseMediaArchiveTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
    }

    private func makeService() -> MemoryArchiveService {
        MemoryArchiveService(rootURL: rootURL)
    }

    /// Файл-источник в staging-директории: 5 байт "dummy".
    private func makeSourceFile(named name: String) throws -> URL {
        let directory = rootURL.appendingPathComponent("staging", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent(name)
        try Data("dummy".utf8).write(to: url)
        return url
    }

    @Test("addMedia копирует файлы в архив, метаданные и манифест")
    func addMediaCopiesFilesAndSavesMetadata() async throws {
        let service = makeService()
        let memory = Memory(title: "Лето", kind: .postcard)
        try await service.save(memory)

        let photoURL = try makeSourceFile(named: "IMG_0001.JPG")
        let videoURL = try makeSourceFile(named: "clip.mov")
        let updated = try await service.addMedia(
            memoryID: memory.id,
            files: [
                MediaImportFile(sourceURL: photoURL, suggestedFilename: "IMG_0001.JPG", isVideo: false),
                MediaImportFile(sourceURL: videoURL, suggestedFilename: "clip.MOV", isVideo: true, duration: 12.5)
            ]
        )

        #expect(updated.photos.count == 1)
        #expect(updated.videos.count == 1)
        let photo = try #require(updated.photos.first)
        let video = try #require(updated.videos.first)

        // Файлы легли в Media/<memoryID>/, расширение — из имени файла в галерее.
        #expect(FileManager.default.fileExists(atPath: rootURL.appendingPathComponent(photo.relativePath).path))
        #expect(FileManager.default.fileExists(atPath: rootURL.appendingPathComponent(video.relativePath).path))
        #expect(photo.relativePath.hasPrefix("Media/\(memory.id.uuidString)/"))
        #expect((photo.relativePath as NSString).pathExtension == "jpg")
        #expect((video.relativePath as NSString).pathExtension == "mov")
        #expect(photo.byteSize == 5)
        #expect(photo.duration == nil)
        #expect(video.duration == 12.5)

        // Манифест сохранён: новый экземпляр сервиса видит те же данные.
        let reloaded = try #require(try await makeService().memory(id: memory.id))
        #expect(reloaded.photos == updated.photos)
        #expect(reloaded.videos == updated.videos)
    }

    @Test("addMedia для неизвестной памяти падает, ничего не копируется")
    func addMediaUnknownMemoryThrows() async throws {
        let service = makeService()
        let file = MediaImportFile(
            sourceURL: try makeSourceFile(named: "a.jpg"),
            suggestedFilename: "a.jpg",
            isVideo: false
        )
        await #expect(throws: MemoryArchiveService.ServiceError.self) {
            _ = try await service.addMedia(memoryID: UUID(), files: [file])
        }
        let mediaDirectory = rootURL.appendingPathComponent("Media", isDirectory: true)
        #expect(!FileManager.default.fileExists(atPath: mediaDirectory.path))
    }

    @Test("addMedia при битом манифесте падает, манифест не перезаписан", arguments: ["not json", "битый манифест"])
    func addMediaCorruptedManifestThrows(contents: String) async throws {
        let service = makeService()
        let memory = Memory(title: "X", kind: .postcard)
        try await service.save(memory)

        let manifestURL = rootURL.appendingPathComponent("memories.json")
        try Data(contents.utf8).write(to: manifestURL)

        let file = MediaImportFile(
            sourceURL: try makeSourceFile(named: "a.jpg"),
            suggestedFilename: "a.jpg",
            isVideo: false
        )
        await #expect(throws: Error.self) {
            _ = try await service.addMedia(memoryID: memory.id, files: [file])
        }
        #expect(try String(contentsOf: manifestURL, encoding: .utf8) == contents)
    }

    @Test("removeMedia удаляет запись и файл, остальные целы")
    func removeMediaDeletesEntryAndFile() async throws {
        let service = makeService()
        let memory = Memory(title: "X", kind: .postcard)
        try await service.save(memory)

        let withMedia = try await service.addMedia(
            memoryID: memory.id,
            files: [
                MediaImportFile(sourceURL: try makeSourceFile(named: "a.jpg"), suggestedFilename: "a.jpg", isVideo: false),
                MediaImportFile(sourceURL: try makeSourceFile(named: "b.mov"), suggestedFilename: "b.mov", isVideo: true)
            ]
        )
        let photo = try #require(withMedia.photos.first)
        let video = try #require(withMedia.videos.first)
        let photoPath = rootURL.appendingPathComponent(photo.relativePath).path
        let videoPath = rootURL.appendingPathComponent(video.relativePath).path

        let updated = try await service.removeMedia(memoryID: memory.id, mediaIDs: [photo.id])
        #expect(updated.photos.isEmpty)
        #expect(updated.videos.count == 1)
        #expect(!FileManager.default.fileExists(atPath: photoPath))
        #expect(FileManager.default.fileExists(atPath: videoPath))

        let reloaded = try #require(try await makeService().memory(id: memory.id))
        #expect(reloaded.photos == updated.photos)
        #expect(reloaded.videos == updated.videos)
    }

    @Test("перестановка порядка фото сохраняется через save")
    func reorderPersistsThroughSave() async throws {
        let service = makeService()
        var memory = Memory(title: "X", kind: .postcard)
        memory.photos = [
            MemoryMediaItem(relativePath: "Media/a.jpg"),
            MemoryMediaItem(relativePath: "Media/b.jpg")
        ]
        try await service.save(memory)

        memory.photos.move(fromOffsets: IndexSet([0]), toOffset: 2)
        try await service.save(memory)

        let reloaded = try #require(try await makeService().memory(id: memory.id))
        #expect(reloaded.photos.map(\.relativePath) == ["Media/b.jpg", "Media/a.jpg"])
    }
}

// MARK: - ViewModel: импорт через пикер

@MainActor
@Suite("MemoryDetailViewModel media")
struct MemoryDetailViewModelMediaTests {
    private let rootURL: URL

    init() throws {
        rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("PulseMediaVMTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
    }

    private func makeContext(loader: PhotosMediaLoaderMock) async throws -> (
        viewModel: MemoryDetailViewModel,
        service: MemoryArchiveService,
        memory: Memory
    ) {
        let service = MemoryArchiveService(rootURL: rootURL)
        let memory = Memory(title: "X", kind: .postcard)
        try await service.save(memory)
        let viewModel = MemoryDetailViewModel(
            memoryID: memory.id,
            archiveService: service,
            mediaLoader: loader,
            trackLibrary: TrackLibraryServiceMock(result: .success([]), delay: .zero),
            network: NetworkServiceMock(),
            audioDownloader: MusicPreviewDownloaderMock()
        )
        return (viewModel, service, memory)
    }

    private func makeSourceFile(named name: String, directory: URL) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent(name)
        try Data("dummy".utf8).write(to: url)
        return url
    }

    @Test("импорт добавляет медиа в воспоминание и сохраняет")
    func importAddsMedia() async throws {
        let staging = FileManager.default.temporaryDirectory
            .appendingPathComponent("PulseMediaVMStaging-\(UUID().uuidString)", isDirectory: true)
        let loader = PhotosMediaLoaderMock(loadedItems: [
            LoadedMediaItem(fileURL: try makeSourceFile(named: "a.jpg", directory: staging), suggestedFilename: "a.jpg", isVideo: false),
            LoadedMediaItem(fileURL: try makeSourceFile(named: "b.mov", directory: staging), suggestedFilename: "b.mov", isVideo: true, duration: 3)
        ])
        let (viewModel, service, memory) = try await makeContext(loader: loader)

        await viewModel.load()
        await viewModel.importMedia(loader.loadedItems)

        #expect(viewModel.memory?.photos.count == 1)
        #expect(viewModel.memory?.videos.count == 1)
        #expect(viewModel.errorMessage == nil)
        let reloaded = try #require(try await service.memory(id: memory.id))
        #expect(reloaded.photos.count == 1)
        #expect(reloaded.videos.count == 1)
    }

    @Test("отмена выбора: пустой список ничего не меняет")
    func emptySelectionIsNoOp() async throws {
        let loader = PhotosMediaLoaderMock(loadedItems: [
            LoadedMediaItem(fileURL: URL(fileURLWithPath: "/tmp/a.jpg"), suggestedFilename: "a.jpg", isVideo: false)
        ])
        let (viewModel, _, memory) = try await makeContext(loader: loader)

        await viewModel.load()
        await viewModel.handleMediaSelection([])

        #expect(loader.loadCallCount == 1)
        #expect(viewModel.memory?.photos.isEmpty == true)
        #expect(viewModel.errorMessage == nil)
        let reloaded = try #require(try await MemoryArchiveService(rootURL: rootURL).memory(id: memory.id))
        #expect(reloaded.photos.isEmpty)
    }

    @Test("ошибка загрузчика появляется в errorMessage")
    func loaderErrorSetsErrorMessage() async throws {
        let loader = PhotosMediaLoaderMock(error: .failed)
        let (viewModel, _, _) = try await makeContext(loader: loader)

        await viewModel.load()
        await viewModel.handleMediaSelection([])

        #expect(viewModel.errorMessage != nil)
        #expect(viewModel.memory?.photos.isEmpty == true)
    }

    @Test("movePhoto меняет порядок и сохраняет")
    func movePhotoPersists() async throws {
        let (viewModel, service, memory) = try await makeContext(loader: PhotosMediaLoaderMock())
        var seeded = memory
        seeded.photos = [
            MemoryMediaItem(relativePath: "Media/a.jpg"),
            MemoryMediaItem(relativePath: "Media/b.jpg")
        ]
        try await service.save(seeded)

        await viewModel.load()
        await viewModel.movePhoto(from: IndexSet([0]), to: 2)

        #expect(viewModel.memory?.photos.map(\.relativePath) == ["Media/b.jpg", "Media/a.jpg"])
        let reloaded = try #require(try await service.memory(id: memory.id))
        #expect(reloaded.photos.map(\.relativePath) == ["Media/b.jpg", "Media/a.jpg"])
    }

    @Test("removeMedia удаляет медиа из воспоминания и хранилища")
    func removeMediaFromViewModel() async throws {
        let (viewModel, service, memory) = try await makeContext(loader: PhotosMediaLoaderMock())
        var seeded = memory
        let item = MemoryMediaItem(relativePath: "Media/x.jpg")
        seeded.photos = [item]
        try await service.save(seeded)

        await viewModel.load()
        await viewModel.removeMedia(item)

        #expect(viewModel.memory?.photos.isEmpty == true)
        let reloaded = try #require(try await service.memory(id: memory.id))
        #expect(reloaded.photos.isEmpty)
    }
}

// MARK: - Миниатюры

@MainActor
@Suite("MemoryMediaThumbnail")
struct MemoryMediaThumbnailTests {
    @Test("фото-миниатюра декодируется из PNG")
    func photoThumbnailDecodes() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("thumb-\(UUID().uuidString).png")
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20))
        let image = renderer.image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 20, height: 20))
        }
        try #require(image.pngData()).write(to: url)
        #expect(MemoryMediaThumbnail.ThumbnailLoader.photoThumbnail(at: url) != nil)
    }

    @Test("битое видео отдаёт nil, а не падает")
    func missingVideoReturnsNil() async {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("missing-\(UUID().uuidString).mov")
        #expect(await MemoryMediaThumbnail.ThumbnailLoader.videoFirstFrame(at: url) == nil)
    }
}
