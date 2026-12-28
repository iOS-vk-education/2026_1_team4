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
        #expect(search.newSongs.isEmpty)
        #expect(search.alreadyAddedCount == 0)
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
        #expect(search.isAlreadyAdded(librarySong()))
        #expect(search.rowState(for: librarySong()) == .inLibrary)
    }

    @Test func marksAlreadyDownloadedTracksRegardlessOfCaseAndSpaces() async {
        let existing = Track(
            title: "  image ",
            artist: "PHLOCALYST & COCABONA",
            duration: 30,
            artworkColor: AppColors.artworkPlaceholder
        )
        library.result = .success([existing])
        let added = librarySong(id: 7, title: "Image", artistName: "Phlocalyst & cocabona")
        let fresh = librarySong(id: 8, title: "Новый трек", artistName: "Исполнитель")
        network.songsResult = [added, fresh]
        let search = model()

        await search.load("bilan")

        #expect(search.state == .results([added, fresh]))
        #expect(search.isAlreadyAdded(added))
        #expect(!search.isAlreadyAdded(fresh))
        #expect(search.rowState(for: added) == .inLibrary)
        #expect(search.rowState(for: fresh) == .available)
        // В выдаче остаются только новые треки, уже добавленный скрыт.
        #expect(search.newSongs == [fresh])
        #expect(search.alreadyAddedCount == 1)
        #expect(search.state == .results([added, fresh]))
    }

    @Test func onlyNewSongsAreShownAndCounted() async {
        let existing = Track(
            title: "Song", artist: "Artist", duration: 30, artworkColor: AppColors.artworkPlaceholder
        )
        library.result = .success([existing])
        let added = librarySong(id: 1, title: "Song", artistName: "Artist")
        let fresh = librarySong(id: 2, title: "Another Song", artistName: "Artist")
        network.songsResult = [added, fresh]
        let search = model()
        await search.load("Artist")

        #expect(search.newSongs == [fresh])
        #expect(search.alreadyAddedCount == 1)
        // Исходные результаты поиска не меняются — скрытие влияет только на отображение.
        #expect(search.state == .results([added, fresh]))

        network.songsResult = [added]
        await search.load("Artist")
        #expect(search.newSongs.isEmpty)
        #expect(search.alreadyAddedCount == 1)
        #expect(search.state == .results([added]))
    }

    @Test func duplicateAttemptShowsAlertAndUpdatesLibraryMarker() async {
        let existing = Track(
            title: " song ", artist: "ARTIST", duration: 30, artworkColor: AppColors.artworkPlaceholder
        )
        library.result = .success([existing])
        let search = model()
        let song = librarySong()

        let added = await search.add(song)

        #expect(!added)
        #expect(search.importError == "Этот трек уже есть в библиотеке.")
        #expect(downloader.downloadCallCount == 0)
        #expect(search.isAlreadyAdded(song))
        #expect(search.rowState(for: song) == .inLibrary)
    }

    @Test func libraryTakesPriorityOverMissingPreviewInRowState() async {
        let existing = Track(
            title: "Song", artist: "Artist", duration: 30, artworkColor: AppColors.artworkPlaceholder
        )
        library.result = .success([existing])
        let noPreviewButAdded = RemoteTrack(
            id: 1, title: "Song", artistName: "Artist", artistID: nil, albumTitle: nil,
            albumID: nil, duration: 30, genre: nil, releaseDate: nil, artworkURL: nil,
            previewURL: nil, pageURL: nil
        )
        let freshWithoutPreview = RemoteTrack(
            id: 2, title: "Other", artistName: "Artist", artistID: nil, albumTitle: nil,
            albumID: nil, duration: 30, genre: nil, releaseDate: nil, artworkURL: nil,
            previewURL: nil, pageURL: nil
        )
        network.songsResult = [noPreviewButAdded, freshWithoutPreview]
        let search = model()
        await search.load("Artist")

        #expect(search.rowState(for: noPreviewButAdded) == .inLibrary)
        #expect(!search.isAlreadyAdded(freshWithoutPreview))
        #expect(search.rowState(for: freshWithoutPreview) == .noPreview)
        #expect(search.newSongs == [freshWithoutPreview])
        #expect(search.alreadyAddedCount == 1)
    }

    @Test func addingTrackReportsProgressThenMarksItAsAdded() async throws {
        let controlled = ControlledPreviewDownloader()
        let search = LibraryITunesSearchViewModel(
            network: network, downloader: controlled, library: library, delay: .zero
        )
        let song = librarySong(id: 5, title: "Image", artistName: "Artist")
        network.songsResult = [song]
        await search.load("Image")
        let task = Task { await search.add(song) }
        var events = controlled.started.stream.makeAsyncIterator()
        let destination = await events.next()
        #expect(destination != nil)
        #expect(search.rowState(for: song) == .adding)
        controlled.finish.continuation.yield(())
        let added = await task.value

        #expect(added)
        #expect(search.rowState(for: song) == .inLibrary)
        #expect(search.isAlreadyAdded(song))
        #expect(search.newSongs.isEmpty)
        #expect(search.alreadyAddedCount == 1)
        #expect(search.state == .results([song]))
    }

    @Test func libraryReadFailureDoesNotBreakSearchResults() async {
        library.result = .failure(.unavailable)
        let song = librarySong()
        network.songsResult = [song]
        let search = model()

        await search.load("Song")

        #expect(search.state == .results([song]))
        #expect(!search.isAlreadyAdded(song))
        #expect(search.rowState(for: song) == .available)
        #expect(search.newSongs == [song])
        #expect(search.alreadyAddedCount == 0)
    }

    @Test func matchesDownloadedITunesTracksByExactRemoteID() async {
        let downloaded = Track(
            title: "Song", artist: "Artist", duration: 30, artworkColor: AppColors.artworkPlaceholder,
            remoteTrackID: 111
        )
        library.result = .success([downloaded])
        let sameTrack = librarySong(id: 111, title: "Song", artistName: "Artist")
        let anotherVersion = librarySong(id: 222, title: "Song", artistName: "Artist")
        network.songsResult = [sameTrack, anotherVersion]
        let search = model()

        await search.load("Song")

        #expect(search.isAlreadyAdded(sameTrack))
        #expect(!search.isAlreadyAdded(anotherVersion))
        #expect(search.rowState(for: sameTrack) == .inLibrary)
        #expect(search.rowState(for: anotherVersion) == .available)
        #expect(search.newSongs == [anotherVersion])
        #expect(search.alreadyAddedCount == 1)
    }

    @Test func differentITunesVersionWithSameTitleAndArtistCanBeAdded() async throws {
        let downloaded = Track(
            title: "Song", artist: "Artist", duration: 30, artworkColor: AppColors.artworkPlaceholder,
            remoteTrackID: 111
        )
        library.result = .success([downloaded])
        let anotherVersion = librarySong(id: 222, title: "Song", artistName: "Artist")
        let search = model()

        let added = await search.add(anotherVersion)

        #expect(added)
        #expect(search.importError == nil)
        #expect(downloader.downloadCallCount == 1)
        let tracks = try await library.fetch()
        #expect(tracks.compactMap(\.remoteTrackID) == [222, 111])
        #expect(search.isAlreadyAdded(anotherVersion))
        #expect(search.isAlreadyAdded(librarySong(id: 111, title: "Song", artistName: "Artist")))
        // Другой трек с тем же названием и исполнителем не считается дубликатом.
        #expect(!search.isAlreadyAdded(librarySong(id: 333, title: "Song", artistName: "Artist")))
    }

    @Test func remoteIDFromSearchResultSurvivesLibraryRoundTrip() async throws {
        let search = model()
        let song = librarySong(id: 777, title: "Image", artistName: "Artist")

        let added = await search.add(song)

        #expect(added)
        let tracks = try await library.fetch()
        let stored = try #require(tracks.first)
        #expect(stored.remoteTrackID == 777)
        #expect(stored.title == "Image")
    }
}

func librarySong(id: Int = 1, title: String = "Song", artistName: String = "Artist") -> RemoteTrack {
    RemoteTrack(
        id: id, title: title, artistName: artistName, artistID: nil, albumTitle: nil,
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
