//
//  PlayerViewModelTests.swift
//  VK_PetProject_MusicPlayerTests
//
//  Created by Daniil Sukhanov on 04.12.2026.
//

import Foundation
import SwiftUI
import Testing
@testable import VK_PetProject_MusicPlayer

@MainActor
@Suite("PlayerViewModel")
struct PlayerViewModelTests {

    @Test("onAppear грузит трек и запускает воспроизведение")
    func onAppearLoadsAndPlays() {
        let (sut, spy, track) = makeSUT()

        sut.onAppear()

        #expect(spy.loadedTrack == track)
        #expect(spy.playCallCount == 1)
    }

    @Test("Повторный onAppear не грузит трек второй раз")
    func onAppearIsIdempotent() {
        let (sut, spy, _) = makeSUT()

        sut.onAppear()
        sut.onAppear()

        #expect(spy.loadCallCount == 1)
        #expect(spy.playCallCount == 1)
    }

    @Test("Кнопка play при паузе вызывает play")
    func playPauseTappedPlays() {
        let (sut, spy, _) = makeSUT()

        sut.playPauseTapped()

        #expect(spy.playCallCount == 1)
        #expect(spy.pauseCallCount == 0)
    }

    @Test("Кнопка pause при воспроизведении вызывает pause")
    func playPauseTappedPauses() {
        let (sut, spy, track) = makeSUT()
        spy.emit(PlaybackState(track: track, isPlaying: true, currentTime: 10, duration: 100))

        sut.playPauseTapped()

        #expect(spy.pauseCallCount == 1)
        #expect(spy.playCallCount == 0)
    }

    @Test("Перемотка назад на 15 секунд")
    func backwardSeeks() {
        let (sut, spy, track) = makeSUT()
        spy.emit(PlaybackState(track: track, isPlaying: true, currentTime: 30, duration: 100))

        sut.backwardTapped()

        #expect(spy.seekCalls == [15])
    }

    @Test("Перемотка вперёд на 15 секунд")
    func forwardSeeks() {
        let (sut, spy, track) = makeSUT()
        spy.emit(PlaybackState(track: track, isPlaying: true, currentTime: 30, duration: 100))

        sut.forwardTapped()

        #expect(spy.seekCalls == [45])
    }

    @Test("Перемотка не выходит за границы трека")
    func seekIsClamped() {
        let (sut, spy, track) = makeSUT()
        spy.emit(PlaybackState(track: track, isPlaying: true, currentTime: 5, duration: 100))

        sut.backwardTapped()
        spy.emit(PlaybackState(track: track, isPlaying: true, currentTime: 95, duration: 100))
        sut.forwardTapped()

        #expect(spy.seekCalls == [0, 100])
    }

    @Test("Слайдер не дёргает сервис до конца жеста")
    func scrubDoesNotSeek() {
        let (sut, spy, _) = makeSUT()

        sut.scrubChanged(0.5)

        #expect(spy.seekCalls.isEmpty)
        #expect(sut.progress == 0.5)
    }

    @Test("Конец жеста применяет перемотку")
    func scrubEndedSeeks() {
        let (sut, spy, _) = makeSUT()

        sut.scrubChanged(0.5)
        sut.scrubEnded()

        #expect(spy.seekCalls == [50])
    }

    @Test("Обновление состояния обновляет таймкоды")
    func stateUpdatesTimecodes() {
        let (sut, spy, track) = makeSUT()
        spy.emit(PlaybackState(track: track, isPlaying: true, currentTime: 65, duration: 100))

        #expect(sut.currentTimeText == "1:05")
        #expect(sut.durationText == "1:40")
    }

    @Test("При нулевой длительности прогресс равен нулю")
    func zeroDurationGivesZeroProgress() {
        let (sut, _, _) = makeSUT(duration: 0)

        #expect(sut.progress == 0)
    }

    @Test("Открытие того же трека не перезапускает воспроизведение")
    func onAppearKeepsPausedSameTrack() {
        let (sut, spy, track) = makeSUT()
        spy.emit(PlaybackState(track: track, isPlaying: false, currentTime: 40, duration: 100))

        sut.onAppear()

        #expect(spy.loadCallCount == 0)
        #expect(spy.playCallCount == 0)
        #expect(sut.currentTimeText == "0:40")
        #expect(sut.isPlaying == false)
    }

    @Test("Открытие другого трека запускает его с начала")
    func onAppearLoadsDifferentTrack() {
        let (sut, spy, _) = makeSUT()
        spy.emit(PlaybackState(
            track: Track(title: "Other", artist: "Artist", duration: 100, artworkColor: .blue),
            isPlaying: true,
            currentTime: 40,
            duration: 100
        ))

        sut.onAppear()

        #expect(spy.loadCallCount == 1)
        #expect(spy.playCallCount == 1)
    }

    @Test("Конец жеста показывает выбранное время, а не прежнее")
    func scrubEndedShowsSelectedTime() {
        let track = Track(title: "Test", artist: "Artist", duration: 100, artworkColor: .red)
        let service = PlayerServiceMock()
        let sut = PlayerViewModel(track: track, playerService: service)
        service.load(track: track)
        service.seek(to: 10)

        sut.scrubChanged(0.6)
        sut.scrubEnded()

        #expect(sut.currentTimeText == "1:00")
    }

    private func makeSUT(duration: TimeInterval = 100) -> (PlayerViewModel, PlayerServiceSpy, Track) {
        let track = Track(
            id: UUID(),
            title: "Test",
            artist: "Artist",
            duration: duration,
            artworkColor: .red
        )
        let spy = PlayerServiceSpy()
        let sut = PlayerViewModel(track: track, playerService: spy)
        return (sut, spy, track)
    }
}
