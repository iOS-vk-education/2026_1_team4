//
//  MemoryModelTests.swift
//  VK_PetProject_MusicPlayerTests
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation
import Testing
@testable import VK_PetProject_MusicPlayer

@Suite("Memory")
struct MemoryModelTests {
    @Test("модель создаётся с уникальным идентификатором и значениями по умолчанию")
    func modelGetsDefaults() {
        let first = Memory(title: "Лето 2026", kind: .postcard)
        let second = Memory(title: "Зима 2026", kind: .video)

        #expect(first.id != second.id)
        #expect(first.kind == .postcard)
        #expect(second.kind == .video)
        #expect(first.details.isEmpty)
        #expect(first.photos.isEmpty)
        #expect(first.videos.isEmpty)
        #expect(first.music == nil)
        #expect(first.eventDate == nil)
        #expect(first.templateID == nil)
        #expect(first.exportedFile == nil)
        #expect(first.textLayers.isEmpty)
        #expect(first.createdAt <= Date.now)
    }

    @Test("локальная музыка — ссылка на трек библиотеки, iTunes — метаданные")
    func musicDistinguishesLocalAndRemote() {
        let local = MemoryMusic.local(trackID: UUID())
        let remote = MemoryMusic.remote(
            trackID: 11,
            title: "Любимка",
            artistName: "NILETTO",
            artworkURL: "https://is1-ssl.mzstatic.com/image/thumb/600x600bb.jpg",
            pageURL: "https://music.apple.com/ru/album/x",
            audioFileRelativePath: nil
        )
        let remoteAgain = MemoryMusic.remote(
            trackID: 11,
            title: "Любимка",
            artistName: "NILETTO",
            artworkURL: "https://is1-ssl.mzstatic.com/image/thumb/600x600bb.jpg",
            pageURL: "https://music.apple.com/ru/album/x",
            audioFileRelativePath: nil
        )

        #expect(local != remote)
        #expect(remote == remoteAgain)

        let unique: Set<MemoryMusic> = [local, remote, remoteAgain]
        #expect(unique.count == 2)
    }

    @Test("структура данных сохраняется и восстанавливается")
    func structureRoundTrips() throws {
        let mediaID = UUID()
        let memory = Memory(
            title: "Отпуск",
            details: "Море и музыка",
            eventDate: Date(timeIntervalSince1970: 1_750_000_000),
            photos: [MemoryMediaItem(relativePath: "Media/\(mediaID.uuidString)/photo.jpg")],
            videos: [MemoryMediaItem(relativePath: "Media/\(mediaID.uuidString)/clip.mov", duration: 12.5)],
            music: .remote(
                trackID: 11,
                title: "Любимка",
                artistName: "NILETTO",
                artworkURL: nil,
                pageURL: nil,
                audioFileRelativePath: "Music/11/preview.m4a"
            ),
            kind: .video,
            templateID: "sunset",
            exportedFile: "Export/\(mediaID.uuidString)/memory.mp4",
            textLayers: [MemoryTextLayer(text: "Лето", startTime: 1, endTime: 4)]
        )
        let localMemory = Memory(
            title: "Локальная",
            music: .local(trackID: UUID()),
            kind: .postcard
        )

        let data = try JSONEncoder().encode([memory, localMemory])
        let restored = try JSONDecoder().decode([Memory].self, from: data)

        #expect(restored == [memory, localMemory])
    }
}