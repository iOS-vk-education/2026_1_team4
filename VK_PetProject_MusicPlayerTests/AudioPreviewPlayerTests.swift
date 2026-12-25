import Foundation
import Testing
@testable import VK_PetProject_MusicPlayer

@MainActor
struct AudioPreviewPlayerTests {
    private final class AudioStub: PreviewAudio {
        var isPlaying = false
        var currentTime: TimeInterval = 0
        var duration: TimeInterval = 30
        var shouldPlay = true
        private(set) var playCallCount = 0
        private(set) var pauseCallCount = 0
        private(set) var stopCallCount = 0

        func play() -> Bool {
            playCallCount += 1
            guard shouldPlay else { return false }
            isPlaying = true
            return true
        }

        func pause() {
            pauseCallCount += 1
            isPlaying = false
        }

        func stop() {
            stopCallCount += 1
            isPlaying = false
            currentTime = 0
        }
    }

    private let id = UUID()
    private let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private let audio = AudioStub()

    private func startedPreview(progressInterval: TimeInterval = 60) throws -> AudioPreviewPlayer {
        try Data().write(to: url)
        let player = AudioPreviewPlayer(progressInterval: progressInterval) { _ in audio }
        player.togglePreview(trackID: id, url: url)
        try #require(player.playingTrackID == id)
        return player
    }

    @Test func switchingTracksStopsPreviousAudio() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        try Data().write(to: url)
        let second = AudioStub()
        second.duration = 12
        second.currentTime = 2
        var clips = [audio, second]
        let player = AudioPreviewPlayer(progressInterval: 60) { _ in clips.removeFirst() }
        player.togglePreview(trackID: id, url: url)
        #expect(audio.isPlaying)
        #expect(player.activeTrackID == id)
        let nextID = UUID()
        player.togglePreview(trackID: nextID, url: url)
        #expect(!audio.isPlaying)
        #expect(second.isPlaying)
        #expect(player.playingTrackID == nextID)
        #expect(player.activeTrackID == nextID)
        #expect(player.duration == 12)
        #expect(player.currentTime == 2)
    }

    @Test func repeatedTapPausesAndResumesKeepingProgress() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let player = try startedPreview()
        audio.currentTime = 4.25
        player.togglePreview(trackID: id, url: url)
        #expect(player.playingTrackID == nil)
        #expect(!player.isPlaying)
        #expect(player.activeTrackID == id)
        #expect(player.currentTime == 4.25)
        #expect(!audio.isPlaying)

        player.togglePreview(trackID: id, url: url)
        #expect(player.playingTrackID == id)
        #expect(player.isPlaying)
        #expect(player.activeTrackID == id)
        #expect(audio.isPlaying)
    }

    @Test func explicitTogglePlaybackWorksOnlyForActiveTrack() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        try Data().write(to: url)
        let stub = audio
        let player = AudioPreviewPlayer(progressInterval: 60) { _ in stub }
        player.togglePlayback()
        #expect(player.activeTrackID == nil)
        #expect(stub.playCallCount == 0)

        player.togglePreview(trackID: id, url: url)
        player.togglePlayback()
        #expect(!player.isPlaying)
        #expect(player.activeTrackID == id)
        #expect(audio.pauseCallCount == 1)

        player.togglePlayback()
        #expect(player.isPlaying)
        #expect(audio.isPlaying)
    }

    @Test func stopClearsPreview() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let player = try startedPreview()
        audio.currentTime = 7
        player.stop()
        #expect(!audio.isPlaying)
        #expect(player.playingTrackID == nil)
        #expect(player.activeTrackID == nil)
        #expect(!player.isPlaying)
        #expect(player.currentTime == 0)
        #expect(player.duration == 0)
        #expect(audio.stopCallCount == 1)
    }

    @Test func missingFileClearsPreview() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let player = try startedPreview()
        player.togglePreview(trackID: UUID(), url: url.appendingPathExtension("missing"))
        #expect(!audio.isPlaying)
        #expect(player.playingTrackID == nil)
        #expect(player.activeTrackID == nil)
    }

    @Test func failedPlayLeavesPlayerIdle() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        try Data().write(to: url)
        let stub = audio
        stub.shouldPlay = false
        let player = AudioPreviewPlayer(progressInterval: 60) { _ in stub }
        player.togglePreview(trackID: id, url: url)
        #expect(player.activeTrackID == nil)
        #expect(!player.isPlaying)
        #expect(player.duration == 0)
        #expect(player.currentTime == 0)
    }

    @Test func seekClampsToTrackBounds() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let player = try startedPreview()

        player.seek(to: 12.5)
        #expect(audio.currentTime == 12.5)
        #expect(player.currentTime == 12.5)

        player.seek(to: -5)
        #expect(audio.currentTime == 0)
        #expect(player.currentTime == 0)

        player.seek(to: 100)
        #expect(audio.currentTime == 30)
        #expect(player.currentTime == 30)
    }

    @Test func seekWhilePausedStaysPaused() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let player = try startedPreview()
        audio.currentTime = 5
        player.togglePlayback()
        #expect(!player.isPlaying)

        player.seek(to: 8.3)
        #expect(!player.isPlaying)
        #expect(player.activeTrackID == id)
        #expect(player.currentTime == 8.3)
        #expect(audio.currentTime == 8.3)

        player.togglePlayback()
        #expect(player.isPlaying)
        #expect(audio.currentTime == 8.3)
    }

    @Test func refreshProgressUpdatesTimeAndResetsAfterFinish() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let player = try startedPreview()
        audio.currentTime = 9.6
        player.refreshProgress()
        #expect(player.currentTime == 9.6)
        #expect(player.duration == 30)
        #expect(player.isPlaying)

        // Имитируем естественное окончание: AVAudioPlayer остановился и вернул время на ноль.
        audio.isPlaying = false
        audio.currentTime = 0
        player.refreshProgress()
        #expect(!player.isPlaying)
        #expect(player.playingTrackID == nil)
        #expect(player.activeTrackID == id)
        #expect(player.currentTime == 0)
        #expect(player.duration == 30)
    }

    @Test func finishedTrackCanRestartFromBeginning() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let player = try startedPreview()
        audio.isPlaying = false
        audio.currentTime = 0
        player.refreshProgress()
        let playsBeforeRestart = audio.playCallCount

        player.togglePlayback()

        #expect(audio.playCallCount == playsBeforeRestart + 1)
        #expect(audio.isPlaying)
        #expect(audio.currentTime == 0)
        #expect(player.isPlaying)
        #expect(player.activeTrackID == id)
        #expect(player.currentTime == 0)
    }

    @Test func progressUpdatesAutomaticallyWhilePlaying() async throws {
        defer { try? FileManager.default.removeItem(at: url) }
        try Data().write(to: url)
        let audio = AudioStub()
        audio.duration = 30
        let player = AudioPreviewPlayer(progressInterval: 0.01) { _ in audio }
        player.togglePreview(trackID: id, url: url)
        audio.currentTime = 7.5

        try await Task.sleep(for: .milliseconds(120))

        #expect(player.currentTime == 7.5)
        #expect(player.isPlaying)
        player.stop()
    }
}
