import Foundation
import Testing
@testable import VK_PetProject_MusicPlayer

@MainActor
struct LibraryViewModelTests {
    @Test func switchingSegmentsKeepsLoadedTracks() async {
        let library = TrackLibraryServiceMock(delay: .zero)
        let list = TrackListViewModel(libraryService: library)
        await list.loadTracks()
        let loaded = list.state
        list.section = .favorites
        #expect(list.state == loaded)
        list.section = .presets
        #expect(list.state == loaded)
        list.section = .tracks
        #expect(list.state == loaded)
        #expect(library.fetchCallCount == 1)
    }

    @Test func importRefreshesTracksAndPersistsPreview() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let library = TrackLibraryService(rootURL: root)
        let downloader = MusicPreviewDownloaderMock()
        let search = LibraryITunesSearchViewModel(
            network: NetworkServiceMock(), downloader: downloader, library: library
        )
        let list = TrackListViewModel(libraryService: library)
        await list.loadTracks()
        list.section = .favorites
        let added = await search.add(librarySong())
        try #require(added)
        await list.refreshAfterImport()
        #expect(list.section == .tracks)
        let reopened = TrackLibraryService(rootURL: root)
        let tracks = try await reopened.fetch()
        #expect(list.state == .content(tracks))
        let track = try #require(tracks.first)
        #expect(track.duration == 30)
        #expect(track.title == "Song")
        #expect(downloader.lastSourceURL == librarySong().previewURL)
        let file = try #require(reopened.fileURL(for: track.id))
        #expect(file.deletingLastPathComponent().lastPathComponent == "Audio")
        #expect(try Data(contentsOf: file) == Data("fake preview audio".utf8))
        #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("library.json").path))
    }

    @Test func deletedMusicKeepsMemoryButBlocksVideoExport() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let library = TrackLibraryService(rootURL: root)
        let archive = MemoryArchiveService(rootURL: root.appendingPathComponent("Archive"))
        let track = librarySong().previewTrack
        let source = try #require(Bundle.main.url(forResource: "music", withExtension: "mp3"))
        try await library.addTrack(track, fileURL: source)
        var memory = Memory(title: "Summer", kind: .postcard)
        memory.music = .local(trackID: track.id)
        try await archive.save(memory)
        try await library.delete(ids: [track.id])
        let memories = try await archive.fetch()
        #expect(memories.map(\.id) == [memory.id])
        let editor = PostcardEditorViewModel(
            memoryID: memory.id, archiveService: archive, trackLibrary: library,
            rendering: PostcardRenderingMock(), videoComposer: VideoComposerMock()
        )
        await editor.load()
        await editor.generateVideo()
        #expect(editor.errorMessage?.contains("выберите музыку заново") == true)
        #expect(editor.generatedVideoFileURL == nil)
    }
}
