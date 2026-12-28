//
//  MemoryMusicSelectionTests.swift
//  VK_PetProject_MusicPlayerTests
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Testing
import Foundation
import SwiftUI
@testable import VK_PetProject_MusicPlayer

// MARK: - Задача 03: выбор музыки (локальные файлы и iTunes)

@MainActor
@Suite("MemoryDetailViewModel music")
struct MemoryMusicSelectionTests {
    private let rootURL: URL

    init() throws {
        rootURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("PulseMusicSelectionTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
    }

    // MARK: Фикстуры

    private func makeService() -> MemoryArchiveService {
        MemoryArchiveService(rootURL: rootURL)
    }

    private func makeMemory(in service: MemoryArchiveService) async throws -> Memory {
        let memory = Memory(title: "Отпуск", kind: .postcard)
        try await service.save(memory)
        return memory
    }

    private func makeTrack(_ title: String) -> Track {
        Track(title: title, artist: "Artist", duration: 30, artworkColor: .blue)
    }

    private func makeRemoteTrack(id: Int = 1, title: String = "Track", previewURL: URL? = URL(string: "https://example.com/preview.m4a")) -> RemoteTrack {
        RemoteTrack(
            id: id,
            title: title,
            artistName: "Artist",
            artistID: nil,
            albumTitle: nil,
            albumID: nil,
            duration: 30,
            genre: nil,
            releaseDate: nil,
            artworkURL: URL(string: "https://example.com/art.jpg"),
            previewURL: previewURL,
            pageURL: URL(string: "https://example.com/page")
        )
    }

    private func makeViewModel(
        service: any MemoryArchiveServiceProtocol,
        memoryID: Memory.ID,
        network: NetworkServiceMock = NetworkServiceMock(),
        trackLibrary: any TrackLibraryServiceProtocol = TrackLibraryServiceMock(result: .success([]), delay: .zero),
        downloader: MusicPreviewDownloaderMock = MusicPreviewDownloaderMock()
    ) -> MemoryDetailViewModel {
        MemoryDetailViewModel(
            memoryID: memoryID,
            archiveService: service,
            mediaLoader: PhotosMediaLoaderMock(),
            trackLibrary: trackLibrary,
            network: network,
            audioDownloader: downloader,
            searchDebounceDuration: .milliseconds(20)
        )
    }

    /// Ждёт больше debounce, чтобы отложенный запрос успел выполниться.
    private func waitPastDebounce() async {
        try? await Task.sleep(for: .milliseconds(150))
    }

    // MARK: - Поиск и debounce

    @Test("Пустой запрос не уходит в сеть и очищает выдачу")
    func emptyQuerySkipsNetwork() async throws {
        let service = makeService()
        let memory = try await makeMemory(in: service)
        let network = NetworkServiceMock()
        network.songsResult = [makeRemoteTrack()]
        let viewModel = makeViewModel(service: service, memoryID: memory.id, network: network)
        await viewModel.load()

        viewModel.itunesSearchTermChanged("jay-z")
        await waitPastDebounce()
        #expect(network.searchCallCount == 1)
        #expect(viewModel.itunesResults.count == 1)

        viewModel.itunesSearchTermChanged("   ")
        #expect(viewModel.itunesResults.isEmpty)
        #expect(!viewModel.isSearchingITunes)
        #expect(network.searchCallCount == 1) // новый запрос не выполнялся
    }

    @Test("Debounce отменяет устаревший поиск: в сеть уходит только последний запрос")
    func debounceCancelsStaleSearch() async throws {
        let service = makeService()
        let memory = try await makeMemory(in: service)
        let network = NetworkServiceMock()
        network.songsResult = [makeRemoteTrack(id: 42, title: "Latest")]
        let viewModel = makeViewModel(service: service, memoryID: memory.id, network: network)
        await viewModel.load()

        viewModel.itunesSearchTermChanged("first")
        viewModel.itunesSearchTermChanged("second") // устаревший отменяется до сети
        await waitPastDebounce()

        #expect(network.searchCallCount == 1)
        #expect(network.lastSearchQuery?.term == "second")
        #expect(viewModel.itunesResults.map(\.title) == ["Latest"])
        #expect(!viewModel.isSearchingITunes)
    }

    @Test("Успешная выдача загружается в состояние и дедуплицируется")
    func successfulResultsLoadAndDeduplicate() async throws {
        let service = makeService()
        let memory = try await makeMemory(in: service)
        let network = NetworkServiceMock()
        network.songsResult = [
            makeRemoteTrack(id: 1, title: "A"),
            makeRemoteTrack(id: 1, title: "A дубль"),
            makeRemoteTrack(id: 2, title: "B")
        ]
        let viewModel = makeViewModel(service: service, memoryID: memory.id, network: network)
        await viewModel.load()

        viewModel.itunesSearchTermChanged("test")
        await waitPastDebounce()

        #expect(viewModel.errorMessage == nil)
        #expect(viewModel.itunesResults.map(\.id) == [1, 2])
    }

    @Test("Ошибка сети показывает сообщение и очищает выдачу")
    func networkErrorShowsMessage() async throws {
        let service = makeService()
        let memory = try await makeMemory(in: service)
        let network = NetworkServiceMock()
        network.songsResult = [makeRemoteTrack()]
        network.error = .transport("нет соединения")
        let viewModel = makeViewModel(service: service, memoryID: memory.id, network: network)
        await viewModel.load()

        viewModel.itunesSearchTermChanged("test")
        await waitPastDebounce()

        #expect(viewModel.itunesResults.isEmpty)
        #expect(viewModel.errorMessage != nil)
        #expect(!viewModel.isSearchingITunes)
    }

    // MARK: - Локальные файлы

    @Test("loadLocalTracks отдаёт библиотеку, ошибка — сообщение")
    func loadLocalTracks() async throws {
        let service = makeService()
        let memory = try await makeMemory(in: service)
        let track = makeTrack("Локальный")
        let library = TrackLibraryServiceMock(result: .success([track]), delay: .zero)
        let viewModel = makeViewModel(service: service, memoryID: memory.id, trackLibrary: library)
        await viewModel.load()

        await viewModel.loadLocalTracks()
        #expect(viewModel.localTracks.map(\.id) == [track.id])

        let failing = TrackLibraryServiceMock(result: .failure(.unavailable), delay: .zero)
        let viewModel2 = makeViewModel(service: service, memoryID: memory.id, trackLibrary: failing)
        await viewModel2.loadLocalTracks()
        #expect(viewModel2.errorMessage != nil)
    }

    @Test("Импорт аудиофайлов добавляет треки в библиотеку")
    func importAudioFilesAddsTracks() async throws {
        let service = makeService()
        let memory = try await makeMemory(in: service)
        let imported = makeTrack("Импортированный")
        let library = TrackLibraryServiceMock(result: .success([]), delay: .zero)
        library.importedTracks = [imported]
        let viewModel = makeViewModel(service: service, memoryID: memory.id, trackLibrary: library)
        await viewModel.load()

        let source = rootURL.appendingPathComponent("song.m4a")
        try Data("dummy".utf8).write(to: source)
        await viewModel.importAudioFiles(urls: [source])

        #expect(viewModel.localTracks.contains { $0.id == imported.id })
    }

    @Test("Выбор локального файла сохраняется в воспоминание и восстанавливается")
    func localSelectionPersistsAndRestores() async throws {
        let service = makeService()
        let memory = try await makeMemory(in: service)
        let track = makeTrack("Локальный")
        let library = TrackLibraryServiceMock(result: .success([track]), delay: .zero)
        let viewModel = makeViewModel(service: service, memoryID: memory.id, trackLibrary: library)
        await viewModel.load()

        await viewModel.selectLocalTrack(track)
        #expect(viewModel.memory?.music == .local(trackID: track.id))

        // Новое состояние сервиса видит тот же выбор.
        let reloaded = try #require(try await service.memory(id: memory.id))
        #expect(reloaded.music == .local(trackID: track.id))

        // Восстановление в новом viewModel.
        let restoredVM = makeViewModel(service: makeService(), memoryID: memory.id, trackLibrary: library)
        await restoredVM.load()
        #expect(restoredVM.memory?.music == .local(trackID: track.id))
    }

    // MARK: - iTunes: скачивание и сохранение

    @Test("Выбор композиции из iTunes скачивает превью и сохраняет метаданные")
    func itunesSelectionDownloadsAndSavesMetadata() async throws {
        let service = makeService()
        let memory = try await makeMemory(in: service)
        let remote = makeRemoteTrack(id: 7, title: "Песня")
        let downloader = MusicPreviewDownloaderMock()
        let viewModel = makeViewModel(service: service, memoryID: memory.id, downloader: downloader)
        await viewModel.load()

        await viewModel.selectITunesTrack(remote)

        #expect(viewModel.errorMessage == nil)
        #expect(downloader.downloadCallCount == 1)
        #expect(downloader.lastSourceURL == remote.previewURL)
        let expectedRelativePath = "Media/\(memory.id.uuidString)/preview.m4a"
        #expect(downloader.lastDestinationURL?.path == rootURL.appendingPathComponent(expectedRelativePath).path)
        // Скачанный файл реально лежит в хранилище (мок пишет байты).
        #expect(FileManager.default.fileExists(atPath: try #require(downloader.lastDestinationURL).path))
        // Метаданные источника и путь к аудио — в воспоминании.
        let saved = try #require(viewModel.memory?.music)
        #expect(saved == .remote(
            trackID: 7,
            title: "Песня",
            artistName: "Artist",
            artworkURL: "https://example.com/art.jpg",
            pageURL: "https://example.com/page",
            audioFileRelativePath: expectedRelativePath
        ))
    }

    @Test("Композиция без previewURL предлагает выбрать локальный файл")
    func trackWithoutPreviewSuggestsLocalFile() async throws {
        let service = makeService()
        let memory = try await makeMemory(in: service)
        let downloader = MusicPreviewDownloaderMock()
        let viewModel = makeViewModel(service: service, memoryID: memory.id, downloader: downloader)
        await viewModel.load()

        await viewModel.selectITunesTrack(makeRemoteTrack(previewURL: nil))

        #expect(downloader.downloadCallCount == 0)
        #expect(viewModel.memory?.music == nil)
        let message = try #require(viewModel.errorMessage)
        #expect(message.contains("превью"))
        #expect(message.contains("локальный файл"))
    }

    @Test("Ошибка скачивания показывает понятное сообщение")
    func downloadFailureShowsMessage() async throws {
        let service = makeService()
        let memory = try await makeMemory(in: service)
        let downloader = MusicPreviewDownloaderMock()
        downloader.error = .downloadFailed("timeout")
        let viewModel = makeViewModel(service: service, memoryID: memory.id, downloader: downloader)
        await viewModel.load()

        await viewModel.selectITunesTrack(makeRemoteTrack())

        #expect(viewModel.memory?.music == nil)
        let message = try #require(viewModel.errorMessage)
        #expect(message.contains("скачать"))
        #expect(message.contains("локальный файл"))
    }

    @Test("Удаление музыки очищает выбор и удаляет скачанный файл")
    func removeMusicClearsSelectionAndFile() async throws {
        let service = makeService()
        let memory = try await makeMemory(in: service)
        let downloader = MusicPreviewDownloaderMock()
        let viewModel = makeViewModel(service: service, memoryID: memory.id, downloader: downloader)
        await viewModel.load()

        await viewModel.selectITunesTrack(makeRemoteTrack())
        let audioURL = try #require(downloader.lastDestinationURL)
        #expect(FileManager.default.fileExists(atPath: audioURL.path))

        await viewModel.removeMusic()
        #expect(viewModel.memory?.music == nil)
        #expect(!FileManager.default.fileExists(atPath: audioURL.path))
    }

    @Test("Повторный выбор iTunes сохраняет UUID библиотеки, локальная копия переживает удаление превью")
    func reuseLibraryTrack() async throws {
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let service = makeService()
        let memory = try await makeMemory(in: service)
        let artworkDownloader = ArtworkDownloaderMock()
        let library = TrackLibraryService(
            rootURL: rootURL.appendingPathComponent("Library"),
            artworkDownloader: artworkDownloader
        )
        let model = makeViewModel(service: service, memoryID: memory.id, trackLibrary: library)
        await model.load()
        await model.selectITunesTrack(makeRemoteTrack())
        let track = try #require(model.localTracks.first)
        #expect(track.remoteTrackID == 1)
        await model.selectITunesTrack(makeRemoteTrack())
        #expect(model.localTracks.map(\.id) == [track.id])
        await model.selectLocalTrack(track)
        let reloaded = try await service.memory(id: memory.id)
        #expect(reloaded?.music == .local(trackID: track.id))
        let file = try #require(library.fileURL(for: track.id))
        #expect(FileManager.default.fileExists(atPath: file.path))
        let artworkURL = try #require(URL(string: "https://example.com/art.jpg"))
        #expect(artworkDownloader.requestedURLs == [artworkURL])
        guard case .local(let artworkFile) = track.artwork else {
            Issue.record("Ожидалась локальная обложка, получено \(track.artwork)")
            return
        }
        #expect(FileManager.default.fileExists(atPath: artworkFile.path))
    }

    @Test("Сбой записи манифеста сохраняет прежнюю музыку и удаляет новое превью")
    func failedReplacement() async throws {
        defer { try? FileManager.default.removeItem(at: rootURL) }
        let service = MemoryArchiveServiceMock(rootURL: rootURL)
        let memory = Memory(title: "Test", kind: .postcard)
        try await service.save(memory)
        let downloader = MusicPreviewDownloaderMock()
        let model = makeViewModel(service: service, memoryID: memory.id, downloader: downloader)
        await model.load()
        await model.selectITunesTrack(makeRemoteTrack())
        let oldFile = try #require(downloader.lastDestinationURL)
        let previous = try #require(model.memory?.music)
        service.error = .unavailable
        await model.selectITunesTrack(makeRemoteTrack(id: 2, title: "Other"))
        let newFile = try #require(downloader.lastDestinationURL)
        #expect(model.errorMessage != nil)
        #expect(model.memory?.music == previous)
        #expect(FileManager.default.fileExists(atPath: oldFile.path))
        #expect(!FileManager.default.fileExists(atPath: newFile.path))
    }
}
