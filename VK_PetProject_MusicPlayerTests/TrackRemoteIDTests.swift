//
//  TrackRemoteIDTests.swift
//  VK_PetProject_MusicPlayerTests
//
//  Created by Daniil Sukhanov on 25.12.2026.
//

import Foundation
import Testing
@testable import VK_PetProject_MusicPlayer

@MainActor
@Suite("iTunes ID трека в библиотеке")
struct TrackRemoteIDTests {
    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("TrackRemoteIDTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test("iTunes ID сохраняется в манифесте после перезапуска и смены избранного")
    func remoteTrackIDPersistsAcrossReload() async throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let libraryRoot = root.appendingPathComponent("Library", isDirectory: true)
        let previewURL = root.appendingPathComponent("preview.m4a")
        try Data("preview audio".utf8).write(to: previewURL)
        let track = Track(
            title: "Image",
            artist: "Phlocalyst & cocabona",
            duration: 30,
            artworkColor: AppColors.artworkPlaceholder,
            remoteTrackID: 123_456_789
        )

        let library = TrackLibraryService(rootURL: libraryRoot)
        try await library.addTrack(track, fileURL: previewURL)

        let reopened = TrackLibraryService(rootURL: libraryRoot)
        let loaded = try #require(try await reopened.fetch().first)
        #expect(loaded.id == track.id)
        #expect(loaded.remoteTrackID == 123_456_789)

        try await reopened.setFavorite(id: track.id, isFavorite: true)
        let afterFavorite = try #require(
            try await TrackLibraryService(rootURL: libraryRoot).fetch().first
        )
        #expect(afterFavorite.remoteTrackID == 123_456_789)
        #expect(afterFavorite.isFavorite)
    }

    @Test("Трек без iTunes ID остаётся локальным после перезагрузки")
    func localTrackKeepsNilRemoteID() async throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let libraryRoot = root.appendingPathComponent("Library", isDirectory: true)
        let previewURL = root.appendingPathComponent("preview.m4a")
        try Data("preview audio".utf8).write(to: previewURL)
        let local = Track(
            title: "Локальный трек",
            artist: "Исполнитель",
            duration: 30,
            artworkColor: AppColors.artworkPlaceholder
        )
        let library = TrackLibraryService(rootURL: libraryRoot)

        try await library.addTrack(local, fileURL: previewURL)

        let reloaded = try #require(
            try await TrackLibraryService(rootURL: libraryRoot).fetch().first
        )
        #expect(reloaded.id == local.id)
        #expect(reloaded.remoteTrackID == nil)
    }
}
