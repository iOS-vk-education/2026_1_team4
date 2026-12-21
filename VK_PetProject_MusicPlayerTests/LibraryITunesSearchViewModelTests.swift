import Foundation
import Testing
@testable import VK_PetProject_MusicPlayer

@MainActor
struct LibraryITunesSearchViewModelTests {
    private let network = NetworkServiceMock()
    private let downloader = MusicPreviewDownloaderMock()
    private let library = TrackLibraryServiceMock(result: .success([]), delay: .zero)

    private func model() -> LibraryITunesSearchViewModel {
        LibraryITunesSearchViewModel(network: network, downloader: downloader, library: library, delay: .zero)
    }

    @Test func blankQueryClearsResults() async {
        let search = model()
        await search.load("   ")
        #expect(search.state == .idle)
        #expect(network.searchCallCount == 0)
    }

    @Test func cancelledQueryDoesNotReachNetwork() async {
        let search = model()
        let stale = Task { await search.load("old") }
        stale.cancel()
        await search.load(" new ")
        await stale.value
        #expect(network.lastSearchQuery?.term == "new")
        #expect(network.searchCallCount == 1)
        #expect(search.state == .empty)
    }

    @Test func retryDeduplicatesByID() async {
        let search = model()
        network.error = .invalidResponse
        await search.load("Song")
        #expect(search.state == .error(NetworkError.invalidResponse.localizedDescription))
        network.error = nil
        let first = librarySong()
        let second = librarySong(id: 2)
        network.songsResult = [first, librarySong(title: "Duplicate"), second]
        await search.load("Song")
        #expect(search.state == .results([first, second]))
    }

    @Test func cancellingDuringDownloadDoesNotImport() async throws {
        let controlled = ControlledPreviewDownloader()
        let search = LibraryITunesSearchViewModel(network: network, downloader: controlled, library: library)
        let task = Task { await search.add(librarySong()) }
        var events = controlled.started.stream.makeAsyncIterator()
        let destination = await events.next()
        let file = try #require(destination)
        task.cancel()
        controlled.finish.continuation.yield(())
        let added = await task.value
        #expect(!added)
        #expect(search.addingID == nil)
        #expect(search.importError == nil)
        #expect(!FileManager.default.fileExists(atPath: file.path))
        let tracks = try await library.fetch()
        #expect(tracks.isEmpty)
    }

    @Test func failedDownloadCanRetryAndCleansUp() async throws {
        let search = model()
        downloader.error = .downloadFailed("Offline")
        let failed = await search.add(librarySong())
        #expect(!failed)
        #expect(search.importError == "Offline")
        #expect(search.addingID == nil)
        downloader.error = nil
        let added = await search.add(librarySong())
        #expect(added)
        #expect(search.importError == nil)
        let file = try #require(downloader.lastDestinationURL)
        #expect(!FileManager.default.fileExists(atPath: file.path))
        let duplicate = await search.add(librarySong())
        #expect(!duplicate)
        #expect(downloader.downloadCallCount == 2)
    }
}

func librarySong(id: Int = 1, title: String = "Song") -> RemoteTrack {
    RemoteTrack(
        id: id, title: title, artistName: "Artist", artistID: nil, albumTitle: nil,
        albumID: nil, duration: 210, genre: nil, releaseDate: nil, artworkURL: nil,
        previewURL: URL(string: "https://example.com/song.m4a"), pageURL: nil
    )
}

private struct ControlledPreviewDownloader: MusicPreviewDownloading {
    let started = AsyncStream<URL>.makeStream()
    let finish = AsyncStream<Void>.makeStream()

    func download(from sourceURL: URL, to destinationURL: URL) async throws {
        started.continuation.yield(destinationURL)
        var events = finish.stream.makeAsyncIterator()
        _ = await events.next()
        // Имитируем загрузчик, который успел записать файл после отмены.
        try Data().write(to: destinationURL)
    }
}
