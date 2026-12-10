//
//  TrackListViewModelTests.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 02.12.2026.
//

import Foundation
import Testing
@testable import VK_PetProject_MusicPlayer

@MainActor
@Suite("TrackListViewModel")
struct TrackListViewModelTests {

    @Test("Успешная загрузка даёт content")
    func loadTracksSuccess() async {
        let expectedTracks = Track.samples
        let service = TrackLibraryServiceMock(result: .success(expectedTracks), delay: .zero)
        let sut = TrackListViewModel(libraryService: service)

        await sut.loadTracks()

        #expect(sut.state == .content(expectedTracks))
        #expect(service.fetchCallCount == 1)
    }

    @Test("Пустой ответ даёт empty")
    func loadTracksEmpty() async {
        let service = TrackLibraryServiceMock(result: .success([]), delay: .zero)
        let sut = TrackListViewModel(libraryService: service)

        await sut.loadTracks()

        #expect(sut.state == .empty)
    }

    @Test("Ошибка даёт error с текстом")
    func loadTracksFailure() async {
        let service = TrackLibraryServiceMock(result: .failure(.unavailable), delay: .zero)
        let sut = TrackListViewModel(libraryService: service)

        await sut.loadTracks()

        guard case .error(let message) = sut.state else {
            Issue.record("Ожидали .error, получили \(sut.state)")
            return
        }
        #expect(message.isEmpty == false)
    }

    @Test("Выбор трека")
    func selectTrack() throws {
        let sut = TrackListViewModel(libraryService: TrackLibraryServiceMock(delay: .zero))
        let track = try #require(Track.samples.first)

        sut.didSelectTrack(track)

        #expect(sut.selectedTrack == track)
    }

    @Test("Очистка выбора обнуляет selectedTrack")
    func clearSelection() async {
        let service = TrackLibraryServiceMock(result: .success(Track.samples), delay: .zero)
        let sut = TrackListViewModel(libraryService: service)

        await sut.loadTracks()
        guard case .content(let tracks) = sut.state, let track = tracks.first else {
            Issue.record("Ожидаем состояние .content с треками")
            return
        }

        sut.didSelectTrack(track)
        #expect(sut.selectedTrack == track)

        sut.clearSelection()
        #expect(sut.selectedTrack == nil)
    }

    @Test("Удаление убирает треки из content")
    func deleteTracks() async {
        let service = TrackLibraryServiceMock(result: .success(Track.samples), delay: .zero)
        let sut = TrackListViewModel(libraryService: service)
        await sut.loadTracks()

        let removed = Track.samples[0]
        sut.selectForDeletion(removed)
        await sut.confirmDeletion()

        guard case .content(let tracks) = sut.state else {
            Issue.record("Ожидали .content, получили \(sut.state)")
            return
        }
        #expect(tracks.contains(removed) == false)
        #expect(tracks.count == Track.samples.count - 1)
        #expect(sut.selectedTrackIDs.isEmpty)
    }

    @Test("Удаление всех выбранных даёт empty")
    func deleteAllTracksGivesEmpty() async {
        let service = TrackLibraryServiceMock(result: .success(Track.samples), delay: .zero)
        let sut = TrackListViewModel(libraryService: service)
        await sut.loadTracks()

        sut.toggleSelectionMode()
        Track.samples.forEach { sut.toggleSelection(for: $0) }
        #expect(sut.selectedTrackIDs == Set(Track.samples.map(\.id)))

        await sut.confirmDeletion()

        #expect(sut.state == .empty)
        #expect(sut.selectedTrackIDs.isEmpty)
    }

    @Test("Отмена удаления снимает выбор")
    func cancelDeletion() async {
        let sut = TrackListViewModel(libraryService: TrackLibraryServiceMock(delay: .zero))
        let track = Track.samples[0]

        sut.selectForDeletion(track)
        #expect(sut.selectedTrackIDs == [track.id])

        sut.clearSelectedTracks()

        #expect(sut.selectedTrackIDs.isEmpty)
    }

    @Test("Сервис вызван ровно один раз")
    func fetchCalledOnce() async {
        let service = TrackLibraryServiceMock(delay: .zero)
        let sut = TrackListViewModel(libraryService: service)

        await sut.loadTracks()

        #expect(service.fetchCallCount == 1)
    }
}
