import Foundation
import Testing
@testable import VK_PetProject_MusicPlayer

@MainActor
struct TrackFavoritesTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private let id = UUID()

    private func withLibrary(_ test: (TrackLibraryService) async throws -> Void) async throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data().write(to: root.appendingPathComponent("song.mp3"))
        let manifest = """
        [{"id":"\(id)","relativePath":"song.mp3","title":"Song","artist":"Artist","duration":42}]
        """
        try Data(manifest.utf8).write(to: root.appendingPathComponent("library.json"))
        try await test(TrackLibraryService(rootURL: root))
    }

    @Test func legacyManifestPreservesTrack() async throws {
        try await withLibrary { service in
            let tracks = try await service.fetch()
            let expected = Track(id: id, title: "Song", artist: "Artist", duration: 42, artworkColor: AppColors.artworkPlaceholder)
            #expect(tracks == [expected])
            #expect(tracks.first?.isFavorite == false)
        }
    }

    @Test func favoriteSurvivesReload() async throws {
        try await withLibrary { service in
            try await service.setFavorite(id: id, isFavorite: true)
            let tracks = try await TrackLibraryService(rootURL: root).fetch()
            #expect(tracks.first?.isFavorite == true)
        }
    }

    @Test func removingFavoriteSurvivesReload() async throws {
        try await withLibrary { service in
            try await service.setFavorite(id: id, isFavorite: true)
            try await service.setFavorite(id: id, isFavorite: false)
            let tracks = try await TrackLibraryService(rootURL: root).fetch()
            #expect(tracks.first?.isFavorite == false)
        }
    }

    @Test func unknownIDLeavesManifestUntouched() async throws {
        try await withLibrary { service in
            let url = root.appendingPathComponent("library.json")
            let original = try Data(contentsOf: url)
            try await service.setFavorite(id: UUID(), isFavorite: true)
            #expect(try Data(contentsOf: url) == original)
        }
    }

    @Test func deletingFavoriteUpdatesListAndStorage() async throws {
        try await withLibrary { service in
            let model = TrackListViewModel(libraryService: service)
            await model.loadTracks()
            guard case .content(let tracks) = model.state else {
                Issue.record("Expected a loaded library")
                return
            }
            let track = try #require(tracks.first)
            await model.toggleFavorite(for: track)
            #expect(model.state.favorites.map(\.id) == [id])
            model.selectForDeletion(track)
            await model.confirmDeletion()
            #expect(model.state.favorites.isEmpty)
            let reloaded = try await TrackLibraryService(rootURL: root).fetch()
            #expect(reloaded.isEmpty)
        }
    }

    @Test func togglingOnlyChangesFavorites() async throws {
        let service = TrackLibraryServiceMock(delay: .zero)
        let model = TrackListViewModel(libraryService: service)
        await model.loadTracks()
        let track = try #require(Track.samples.first)
        model.toggleSelection(for: track)
        await model.toggleFavorite(for: track)
        #expect(model.state.favorites.map(\.id) == [track.id])
        #expect(model.selectedTrack == nil)
        #expect(model.selectedTrackIDs == [track.id])
        await model.toggleFavorite(for: track)
        #expect(model.state.favorites.isEmpty)
    }
}
