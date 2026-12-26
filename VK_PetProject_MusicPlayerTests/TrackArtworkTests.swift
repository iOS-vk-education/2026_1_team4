//
//  TrackArtworkTests.swift
//  VK_PetProject_MusicPlayerTests
//
//  Created by Daniil Sukhanov on 25.12.2026.
//

import Foundation
import Testing
import UIKit
@testable import VK_PetProject_MusicPlayer

@MainActor
@Suite("Обложки треков библиотеки")
struct TrackArtworkTests {
    // MARK: - Helpers

    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("TrackArtworkTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func writePreviewAudio(to url: URL) throws {
        try Data("preview audio".utf8).write(to: url)
    }

    private func makeTrack(title: String, artworkURL: URL?) -> Track {
        Track(
            title: title,
            artist: "Phlocalyst & cocabona",
            duration: 30,
            artworkColor: AppColors.artworkPlaceholder,
            artworkURL: artworkURL
        )
    }

    private func artworkDirectoryIsEmpty(_ libraryRoot: URL) -> Bool {
        let directory = libraryRoot.appendingPathComponent("Artwork", isDirectory: true)
        return (try? FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty) ?? true
    }

    // MARK: - Тесты

    private var metadataSong: RemoteTrack {
        RemoteTrack(id: 17, title: "Song", artistName: "Artist", artistID: nil,
                    albumTitle: "Album", albumID: nil, duration: 245, genre: "Jazz",
                    releaseDate: Date(timeIntervalSince1970: 123456),
                    artworkURL: URL(string: "https://example.com/cover.jpg"), previewURL: nil, pageURL: nil)
    }

    @Test("Поиск не выбирает даже единственный результат и сбрасывает выбор при правке запроса")
    func manualSelection() async {
        let network = NetworkServiceMock()
        network.songsResult = [metadataSong]
        let track = Track(title: "01. Artist - Song (Remix) (320 kbps).mp3", artist: "Неизвестный исполнитель",
                          duration: 65, artworkColor: AppColors.artworkPlaceholder)
        let model = MetadataSearchModel(track: track, network: network, delay: .zero)
        #expect(model.query == "Artist Song Remix")
        #expect(network.searchCallCount == 0)
        await model.load()
        #expect(model.state == .results([metadataSong]))
        #expect(model.selected == nil)
        model.selected = metadataSong
        model.query = "Другой трек"
        #expect(model.selected == nil)
        #expect(model.state == .idle)
    }

    @Test("Для технического имени поиск ждёт ручного ввода")
    func unnamedFile() async {
        let network = NetworkServiceMock()
        let track = Track(title: "audio_1738291", artist: "Неизвестный исполнитель",
                          duration: 65, artworkColor: AppColors.artworkPlaceholder)
        let model = MetadataSearchModel(track: track, network: network, delay: .zero)
        await model.load()
        #expect(model.query.isEmpty)
        #expect(network.searchCallCount == 0)
        #expect(track.needsMetadata)
        #expect(!metadataSong.previewTrack.canEditMetadata)
    }

    @Test("Данные сохраняются отдельно и сбрасываются без изменения обоих аудиофайлов")
    func reversibleMetadata() async throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("original.mp3")
        let bytes = Data([0, 1, 2, 255, 17])
        try bytes.write(to: source)
        let downloader = ArtworkDownloaderMock(data: ArtworkDownloaderMock.samplePNG)
        let library = TrackLibraryService(rootURL: root, artworkDownloader: downloader)
        let track = makeTrack(title: "Original", artworkURL: nil)
        try await library.addTrack(track, fileURL: source)
        let stored = try #require(library.fileURL(for: track.id))
        try await library.setFavorite(id: track.id, isFavorite: true)
        try await library.setMetadata(id: track.id, song: metadataSong)
        let reopened = TrackLibraryService(rootURL: root)
        let updated = try #require(try await reopened.fetch().first)
        #expect(updated.id == track.id)
        #expect(updated.title == metadataSong.title)
        #expect(updated.artist == metadataSong.artistName)
        #expect(updated.remoteTrackID == metadataSong.id)
        #expect(updated.metadata?.album == metadataSong.albumTitle)
        #expect(updated.metadata?.genre == metadataSong.genre)
        #expect(updated.metadata?.releaseDate == metadataSong.releaseDate)
        #expect(updated.duration == track.duration)
        #expect(updated.isFavorite)
        #expect(!updated.needsMetadata && updated.canEditMetadata)
        #expect(reopened.fileURL(for: track.id) == stored)
        #expect(try Data(contentsOf: stored) == bytes)
        #expect(try Data(contentsOf: source) == bytes)
        guard case .local(let cover) = updated.artwork else { Issue.record("Нет обложки"); return }
        #expect(try Data(contentsOf: cover) == ArtworkDownloaderMock.samplePNG)
        try await reopened.setMetadata(id: track.id, song: nil)
        var original = track
        original.isFavorite = true
        #expect(try await reopened.fetch() == [original])
        #expect(artworkDirectoryIsEmpty(root))
        #expect(try Data(contentsOf: stored) == bytes)
        #expect(try Data(contentsOf: source) == bytes)
    }

    @Test("Ошибка обложки не оставляет частично обновлённый трек")
    func metadataFailure() async throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("original.mp3")
        try writePreviewAudio(to: source)
        let library = TrackLibraryService(rootURL: root, artworkDownloader: ArtworkDownloaderMock(data: Data()))
        let track = makeTrack(title: "Original", artworkURL: nil)
        try await library.addTrack(track, fileURL: source)
        do {
            try await library.setMetadata(id: track.id, song: metadataSong)
            Issue.record("Ожидалась ошибка обложки")
        } catch TrackLibraryService.ServiceError.artworkFailed {}
        #expect(try await library.fetch() == [track])
        #expect(artworkDirectoryIsEmpty(root))
    }

    @Test("Обложка из iTunes скачивается в библиотеку и остаётся локальной после перезапуска")
    func downloadedArtworkPersistsLocally() async throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let libraryRoot = root.appendingPathComponent("Library", isDirectory: true)
        let previewURL = root.appendingPathComponent("preview.m4a")
        try writePreviewAudio(to: previewURL)
        let artworkURL = try #require(URL(string: "https://example.com/artwork/600x600bb.jpg"))
        let artworkData = ArtworkDownloaderMock.samplePNG
        let downloader = ArtworkDownloaderMock(data: artworkData)
        let library = TrackLibraryService(rootURL: libraryRoot, artworkDownloader: downloader)
        let track = makeTrack(title: "Image", artworkURL: artworkURL)

        try await library.addTrack(track, fileURL: previewURL)

        #expect(downloader.requestedURLs == [artworkURL])
        let expectedFile = libraryRoot.appendingPathComponent("Artwork/\(track.id.uuidString).jpg")
        #expect(FileManager.default.fileExists(atPath: expectedFile.path))
        #expect(try Data(contentsOf: expectedFile) == artworkData)

        let loaded = try #require(try await library.fetch().first)
        #expect(loaded.id == track.id)
        #expect(loaded.title == "Image")
        #expect(loaded.artist == "Phlocalyst & cocabona")
        #expect(loaded.artwork == .local(expectedFile))

        // «Перезапуск» без сети: обложка читается с диска, загрузчик не вызывается.
        let offlineDownloader = ArtworkDownloaderMock(error: URLError(.notConnectedToInternet))
        let reopened = TrackLibraryService(rootURL: libraryRoot, artworkDownloader: offlineDownloader)
        let reloaded = try #require(try await reopened.fetch().first)
        #expect(reloaded.artwork == .local(expectedFile))
        #expect(try Data(contentsOf: expectedFile) == artworkData)
        #expect(offlineDownloader.requestedURLs.isEmpty)
        #expect(reopened.fileURL(for: track.id) != nil)
    }

    @Test("Ошибка скачивания обложки не мешает добавить трек — он получает плейсхолдер")
    func artworkDownloadFailureFallsBackToPlaceholder() async throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let libraryRoot = root.appendingPathComponent("Library", isDirectory: true)
        let previewURL = root.appendingPathComponent("preview.m4a")
        try writePreviewAudio(to: previewURL)
        let artworkURL = try #require(URL(string: "https://example.com/artwork/cover.jpg"))
        let downloader = ArtworkDownloaderMock(error: ArtworkDownloadError.httpStatus(503))
        let library = TrackLibraryService(rootURL: libraryRoot, artworkDownloader: downloader)
        let track = makeTrack(title: "Image", artworkURL: artworkURL)

        try await library.addTrack(track, fileURL: previewURL)

        #expect(downloader.requestedURLs == [artworkURL])
        let loaded = try #require(try await library.fetch().first)
        #expect(loaded.id == track.id)
        #expect(loaded.title == "Image")
        guard case .placeholder = loaded.artwork else {
            Issue.record("Ожидался плейсхолдер, получено \(loaded.artwork)")
            return
        }
        #expect(artworkDirectoryIsEmpty(libraryRoot))
        let audioURL = try #require(library.fileURL(for: track.id))
        #expect(FileManager.default.fileExists(atPath: audioURL.path))

        // При следующей загрузке библиотека не пытается скачивать обложку заново.
        let reopened = TrackLibraryService(
            rootURL: libraryRoot,
            artworkDownloader: ArtworkDownloaderMock(error: URLError(.timedOut))
        )
        let reloaded = try #require(try await reopened.fetch().first)
        guard case .placeholder = reloaded.artwork else {
            Issue.record("Ожидался плейсхолдер после перезапуска, получено \(reloaded.artwork)")
            return
        }
        #expect(reopened.fileURL(for: track.id) != nil)
    }

    @Test("Некорректные данные обложки не сохраняются как изображение")
    func invalidArtworkDataFallsBackToPlaceholder() async throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let libraryRoot = root.appendingPathComponent("Library", isDirectory: true)
        let previewURL = root.appendingPathComponent("preview.m4a")
        try writePreviewAudio(to: previewURL)
        let artworkURL = try #require(URL(string: "https://example.com/artwork/cover.jpg"))
        let downloader = ArtworkDownloaderMock(data: Data("это не картинка".utf8))
        let library = TrackLibraryService(rootURL: libraryRoot, artworkDownloader: downloader)
        let track = makeTrack(title: "Image", artworkURL: artworkURL)

        try await library.addTrack(track, fileURL: previewURL)

        #expect(downloader.requestedURLs == [artworkURL])
        let loaded = try #require(try await library.fetch().first)
        #expect(loaded.id == track.id)
        guard case .placeholder = loaded.artwork else {
            Issue.record("Ожидался плейсхолдер, получено \(loaded.artwork)")
            return
        }
        #expect(artworkDirectoryIsEmpty(libraryRoot))
    }

    @Test("Пропавший файл обложки не ломает загрузку трека")
    func missingArtworkFileFallsBackToPlaceholder() async throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let libraryRoot = root.appendingPathComponent("Library", isDirectory: true)
        let previewURL = root.appendingPathComponent("preview.m4a")
        try writePreviewAudio(to: previewURL)
        let artworkURL = try #require(URL(string: "https://example.com/artwork/cover.jpg"))
        let library = TrackLibraryService(rootURL: libraryRoot, artworkDownloader: ArtworkDownloaderMock())
        let track = makeTrack(title: "Image", artworkURL: artworkURL)
        try await library.addTrack(track, fileURL: previewURL)

        let artworkFile = libraryRoot.appendingPathComponent("Artwork/\(track.id.uuidString).jpg")
        #expect(FileManager.default.fileExists(atPath: artworkFile.path))
        try FileManager.default.removeItem(at: artworkFile)

        let reopened = TrackLibraryService(rootURL: libraryRoot, artworkDownloader: ArtworkDownloaderMock())
        let reloaded = try #require(try await reopened.fetch().first)
        #expect(reloaded.id == track.id)
        guard case .placeholder = reloaded.artwork else {
            Issue.record("Ожидался плейсхолдер, получено \(reloaded.artwork)")
            return
        }
        #expect(reopened.fileURL(for: track.id) != nil)
    }

    @Test("Удаление трека удаляет его обложку и не трогает обложки остальных")
    func deletingTrackRemovesOnlyItsArtwork() async throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let libraryRoot = root.appendingPathComponent("Library", isDirectory: true)
        let previewURL = root.appendingPathComponent("preview.m4a")
        try writePreviewAudio(to: previewURL)
        let downloader = ArtworkDownloaderMock()
        let library = TrackLibraryService(rootURL: libraryRoot, artworkDownloader: downloader)
        let firstURL = try #require(URL(string: "https://example.com/artwork/first.jpg"))
        let secondURL = try #require(URL(string: "https://example.com/artwork/second.jpg"))
        let first = makeTrack(title: "First", artworkURL: firstURL)
        let second = makeTrack(title: "Second", artworkURL: secondURL)
        try await library.addTrack(first, fileURL: previewURL)
        try await library.addTrack(second, fileURL: previewURL)
        #expect(downloader.requestedURLs == [firstURL, secondURL])

        let firstArtwork = libraryRoot.appendingPathComponent("Artwork/\(first.id.uuidString).jpg")
        let secondArtwork = libraryRoot.appendingPathComponent("Artwork/\(second.id.uuidString).jpg")
        #expect(FileManager.default.fileExists(atPath: firstArtwork.path))
        #expect(FileManager.default.fileExists(atPath: secondArtwork.path))

        try await library.delete(ids: [first.id])

        #expect(!FileManager.default.fileExists(atPath: firstArtwork.path))
        #expect(FileManager.default.fileExists(atPath: secondArtwork.path))
        let remaining = try await library.fetch()
        #expect(remaining.map(\.id) == [second.id])
        #expect(remaining.first?.artwork == .local(secondArtwork))
    }

    @Test("Трек, добавленный из поиска iTunes, получает локальную обложку")
    func itunesSearchImportStoresLocalArtwork() async throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let libraryRoot = root.appendingPathComponent("Library", isDirectory: true)
        let artworkURL = try #require(
            URL(string: "https://is1-ssl.mzstatic.com/image/thumb/Music125/v4/cover/600x600bb.jpg")
        )
        let artworkData = ArtworkDownloaderMock.samplePNG
        let artworkDownloader = ArtworkDownloaderMock(data: artworkData)
        let library = TrackLibraryService(rootURL: libraryRoot, artworkDownloader: artworkDownloader)
        let previewDownloader = MusicPreviewDownloaderMock()
        let search = LibraryITunesSearchViewModel(
            network: NetworkServiceMock(),
            downloader: previewDownloader,
            library: library,
            delay: .zero
        )
        let song = RemoteTrack(
            id: 42,
            title: "Image",
            artistName: "Phlocalyst & cocabona",
            artistID: nil,
            albumTitle: nil,
            albumID: nil,
            duration: 30,
            genre: nil,
            releaseDate: nil,
            artworkURL: artworkURL,
            previewURL: URL(string: "https://example.com/preview.m4a")!,
            pageURL: nil
        )

        let added = await search.add(song)

        #expect(added)
        #expect(search.importError == nil)
        #expect(artworkDownloader.requestedURLs == [artworkURL])
        #expect(previewDownloader.lastDestinationURL != nil)
        let loaded = try #require(try await library.fetch().first)
        #expect(loaded.title == "Image")
        #expect(loaded.artist == "Phlocalyst & cocabona")
        #expect(loaded.remoteTrackID == song.id)
        guard case .local(let artworkFile) = loaded.artwork else {
            Issue.record("Ожидалась локальная обложка, получено \(loaded.artwork)")
            return
        }
        #expect(artworkFile.deletingLastPathComponent().lastPathComponent == "Artwork")
        #expect(FileManager.default.fileExists(atPath: artworkFile.path))
        #expect(try Data(contentsOf: artworkFile) == artworkData)
    }
}
