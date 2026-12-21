import Foundation
import Testing
@testable import VK_PetProject_MusicPlayer

@MainActor
struct AudioPreviewPlayerTests {
    private final class AudioStub: PreviewAudio {
        var isPlaying = false

        func play() -> Bool {
            isPlaying = true
            return true
        }

        func pause() { isPlaying = false }
        func stop() { isPlaying = false }
    }

    private let id = UUID()
    private let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private let audio = AudioStub()

    private func startedPreview() throws -> AudioPreviewPlayer {
        try Data().write(to: url)
        let player = AudioPreviewPlayer { _ in audio }
        player.togglePreview(trackID: id, url: url)
        try #require(player.playingTrackID == id)
        return player
    }

    @Test func switchingTracksStopsPreviousAudio() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        try Data().write(to: url)
        let second = AudioStub()
        var clips = [audio, second]
        let player = AudioPreviewPlayer { _ in clips.removeFirst() }
        player.togglePreview(trackID: id, url: url)
        #expect(audio.isPlaying)
        let nextID = UUID()
        player.togglePreview(trackID: nextID, url: url)
        #expect(!audio.isPlaying)
        #expect(second.isPlaying)
        #expect(player.playingTrackID == nextID)
    }

    @Test func repeatedTapPausesAndResumes() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let player = try startedPreview()
        player.togglePreview(trackID: id, url: url)
        #expect(player.playingTrackID == nil)
        #expect(!audio.isPlaying)
        player.togglePreview(trackID: id, url: url)
        #expect(player.playingTrackID == id)
    }

    @Test func stopClearsPreview() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let player = try startedPreview()
        player.stop()
        #expect(!audio.isPlaying)
        #expect(player.playingTrackID == nil)
    }

    @Test func missingFileClearsPreview() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let player = try startedPreview()
        player.togglePreview(trackID: UUID(), url: url.appendingPathExtension("missing"))
        #expect(!audio.isPlaying)
        #expect(player.playingTrackID == nil)
    }
}
