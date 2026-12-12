//
//  PlayerServiceTests.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation
import SwiftUI
import Testing
@testable import VK_PetProject_MusicPlayer

@MainActor
@Suite("PlayerService")
struct PlayerServiceTests {
    @Test("load заполняет состояние треком без воспроизведения")
    func loadSetsState() throws {
        let track = makeTrack()
        let service = PlayerService(libraryService: BundledAudioLibraryStub())

        service.load(track: track)

        let state = try #require(service.state)
        #expect(state.track == track)
        #expect(state.isPlaying == false)
        #expect(state.currentTime == 0)
        #expect(state.duration > 0)
    }

    @Test("play и pause переключают isPlaying")
    func playPauseTogglesState() throws {
        let service = PlayerService(libraryService: BundledAudioLibraryStub())
        service.load(track: makeTrack())

        service.play()
        #expect(service.state?.isPlaying == true)

        service.pause()
        #expect(service.state?.isPlaying == false)
    }

    @Test("seek ограничивает позицию границами трека")
    func seekClampsToTrackBounds() throws {
        let service = PlayerService(libraryService: BundledAudioLibraryStub())
        service.load(track: makeTrack())
        let duration = try #require(service.state?.duration)

        service.seek(to: -5)
        #expect(service.state?.currentTime == 0)

        service.seek(to: duration + 100)
        #expect(service.state?.currentTime == duration)
    }

    @Test("отсутствующий файл не роняет загрузку")
    func loadWithMissingFileKeepsState() {
        let track = makeTrack()
        let service = PlayerService(libraryService: MissingFileLibraryStub())

        service.load(track: track)

        #expect(service.state?.track == track)
        #expect(service.state?.duration == track.duration)
    }

    private func makeTrack() -> Track {
        Track(title: "Test", artist: "Test Artist", duration: 30, artworkColor: .red)
    }
}

// MARK: - Заглушки библиотеки

/// Библиотека с реальным music.mp3 из бандла приложения (тест-хост).
@MainActor
private final class BundledAudioLibraryStub: TrackLibraryServiceProtocol {
    private let fileURL: URL? = Bundle.main.url(forResource: "music", withExtension: "mp3")

    func fetch() async throws -> [Track] { [] }
    func importTracks(from urls: [URL]) async throws -> [Track] { [] }
    func addTrack(_ track: Track, fileURL: URL) async throws {}
    func delete(ids: Set<Track.ID>) async throws {}
    func fileURL(for id: Track.ID) -> URL? { fileURL }
}

/// Библиотека без файлов: fileURL всегда nil.
@MainActor
private final class MissingFileLibraryStub: TrackLibraryServiceProtocol {
    func fetch() async throws -> [Track] { [] }
    func importTracks(from urls: [URL]) async throws -> [Track] { [] }
    func addTrack(_ track: Track, fileURL: URL) async throws {}
    func delete(ids: Set<Track.ID>) async throws {}
    func fileURL(for id: Track.ID) -> URL? { nil }
}