import Foundation
import Testing
@testable import VK_PetProject_MusicPlayer

@MainActor
struct AudioPreviewPlayerTests {
    private struct ActivationFailure: Error {}

    /// Потокобезопасная заглушка: её вызывают и главный актор теста, и фоновый аудио-актор.
    private final class AudioStub: PreviewAudio, @unchecked Sendable {
        private let lock = NSLock()
        private var _isPlaying = false
        private var _currentTime: TimeInterval = 0
        private var _duration: TimeInterval = 30
        private var _shouldPlay = true
        private var _playCallCount = 0
        private var _pauseCallCount = 0
        private var _stopCallCount = 0

        var isPlaying: Bool {
            get { lock.withLock { _isPlaying } }
            set { lock.withLock { _isPlaying = newValue } }
        }

        var currentTime: TimeInterval {
            get { lock.withLock { _currentTime } }
            set { lock.withLock { _currentTime = newValue } }
        }

        var duration: TimeInterval {
            get { lock.withLock { _duration } }
            set { lock.withLock { _duration = newValue } }
        }

        var shouldPlay: Bool {
            get { lock.withLock { _shouldPlay } }
            set { lock.withLock { _shouldPlay = newValue } }
        }

        var playCallCount: Int {
            get { lock.withLock { _playCallCount } }
        }

        var pauseCallCount: Int {
            get { lock.withLock { _pauseCallCount } }
        }

        var stopCallCount: Int {
            get { lock.withLock { _stopCallCount } }
        }

        func play() -> Bool {
            lock.withLock {
                _playCallCount += 1
                guard _shouldPlay else { return false }
                _isPlaying = true
                return true
            }
        }

        func pause() {
            lock.withLock {
                _pauseCallCount += 1
                _isPlaying = false
            }
        }

        func stop() {
            lock.withLock {
                _stopCallCount += 1
                _isPlaying = false
                _currentTime = 0
            }
        }
    }

    /// Очередь заглушек для последовательных запусков треков.
    private final class AudioQueue: @unchecked Sendable {
        private let lock = NSLock()
        private var items: [AudioStub]

        init(_ items: [AudioStub]) {
            self.items = items
        }

        func next() -> AudioStub {
            lock.withLock { items.removeFirst() }
        }
    }

    private final class EventLog: @unchecked Sendable {
        private let lock = NSLock()
        private var storage: [String] = []

        func append(_ event: String) {
            lock.withLock { storage.append(event) }
        }

        var values: [String] {
            lock.withLock { storage }
        }
    }

    private final class URLRecorder: @unchecked Sendable {
        private let lock = NSLock()
        private var storage: [URL] = []

        func record(_ url: URL) {
            lock.withLock { storage.append(url) }
        }

        var values: [URL] {
            lock.withLock { storage }
        }
    }

    private let id = UUID()
    private let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private let audio = AudioStub()

    private func startedPreview(progressInterval: TimeInterval = 60) async throws -> AudioPreviewPlayer {
        try Data().write(to: url)
        let stub = audio
        let player = AudioPreviewPlayer(progressInterval: progressInterval) { _ in stub }
        await player.togglePreview(trackID: id, url: url)
        try #require(player.playingTrackID == id)
        return player
    }

    @Test func activatesSessionBeforeStartingPlayback() async throws {
        defer { try? FileManager.default.removeItem(at: url) }
        try Data().write(to: url)
        let stub = AudioStub()
        stub.duration = 15
        let events = EventLog()
        let player = AudioPreviewPlayer(
            progressInterval: 60,
            activateAudioSession: { events.append("activate") },
            makeAudio: { _ in
                events.append("make")
                return stub
            }
        )

        await player.togglePreview(trackID: id, url: url)

        #expect(events.values == ["activate", "make"])
        #expect(stub.playCallCount == 1)
        #expect(player.isPlaying)
        #expect(player.activeTrackID == id)
        #expect(player.duration == 15)
    }

    @Test func activationFailureLeavesPlayerIdleAndAllowsRetry() async throws {
        defer { try? FileManager.default.removeItem(at: url) }
        try Data().write(to: url)
        let stub = AudioStub()
        var activationCount = 0
        let player = AudioPreviewPlayer(
            progressInterval: 60,
            activateAudioSession: {
                activationCount += 1
                throw ActivationFailure()
            },
            makeAudio: { _ in stub }
        )

        await player.togglePreview(trackID: id, url: url)

        #expect(activationCount == 1)
        #expect(stub.playCallCount == 0)
        #expect(player.activeTrackID == nil)
        #expect(!player.isPlaying)
        #expect(player.duration == 0)

        await player.togglePreview(trackID: id, url: url)
        #expect(activationCount == 2)
        #expect(stub.playCallCount == 0)
        #expect(player.activeTrackID == nil)
        await player.waitForPendingStop()
    }

    @Test func sessionIsActivatedOnlyOnceForSwitchesAndResumes() async throws {
        defer { try? FileManager.default.removeItem(at: url) }
        try Data().write(to: url)
        let first = AudioStub()
        let second = AudioStub()
        let clips = AudioQueue([first, second])
        var activationCount = 0
        let player = AudioPreviewPlayer(
            progressInterval: 60,
            activateAudioSession: { activationCount += 1 },
            makeAudio: { _ in clips.next() }
        )

        await player.togglePreview(trackID: id, url: url)
        await player.togglePlayback()
        await player.togglePlayback()
        await player.togglePreview(trackID: UUID(), url: url)

        #expect(activationCount == 1)
        #expect(first.playCallCount == 2)
        #expect(second.playCallCount == 1)
        #expect(player.isPlaying)
    }

    @Test func switchingTracksWhileActivationIsPendingStartsOnlyLatestRequest() async throws {
        let firstURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let secondURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {
            try? FileManager.default.removeItem(at: firstURL)
            try? FileManager.default.removeItem(at: secondURL)
        }
        try Data().write(to: firstURL)
        try Data().write(to: secondURL)
        let firstAudio = AudioStub()
        let secondAudio = AudioStub()
        let started = AsyncStream<Int>.makeStream()
        let release = AsyncStream<Void>.makeStream()
        var activationCount = 0
        let recorder = URLRecorder()
        let player = AudioPreviewPlayer(
            progressInterval: 60,
            activateAudioSession: {
                activationCount += 1
                started.continuation.yield(activationCount)
                var releases = release.stream.makeAsyncIterator()
                _ = await releases.next()
            },
            makeAudio: { requestURL in
                recorder.record(requestURL)
                return requestURL == firstURL ? firstAudio : secondAudio
            }
        )

        let firstTask = Task { await player.togglePreview(trackID: UUID(), url: firstURL) }
        var activationEvents = started.stream.makeAsyncIterator()
        _ = await activationEvents.next()
        let secondTask = Task { await player.togglePreview(trackID: UUID(), url: secondURL) }
        _ = await activationEvents.next()

        release.continuation.yield(())
        release.continuation.yield(())
        await firstTask.value
        await secondTask.value

        #expect(recorder.values == [secondURL])
        #expect(firstAudio.playCallCount == 0)
        #expect(secondAudio.playCallCount == 1)
        #expect(player.activeTrackID != nil)
        #expect(player.isPlaying)
    }

    @Test func switchingTracksStopsPreviousAudio() async throws {
        defer { try? FileManager.default.removeItem(at: url) }
        try Data().write(to: url)
        let second = AudioStub()
        second.duration = 12
        second.currentTime = 2
        let clips = AudioQueue([audio, second])
        let player = AudioPreviewPlayer(progressInterval: 60) { _ in clips.next() }
        await player.togglePreview(trackID: id, url: url)
        #expect(audio.isPlaying)
        #expect(player.activeTrackID == id)
        let nextID = UUID()
        await player.togglePreview(trackID: nextID, url: url)
        #expect(!audio.isPlaying)
        #expect(second.isPlaying)
        #expect(player.playingTrackID == nextID)
        #expect(player.activeTrackID == nextID)
        #expect(player.duration == 12)
        #expect(player.currentTime == 2)
    }

    @Test func repeatedTapPausesAndResumesKeepingProgress() async throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let player = try await startedPreview()
        audio.currentTime = 4.25
        await player.togglePreview(trackID: id, url: url)
        #expect(player.playingTrackID == nil)
        #expect(!player.isPlaying)
        #expect(player.activeTrackID == id)
        #expect(player.currentTime == 4.25)
        #expect(!audio.isPlaying)

        await player.togglePreview(trackID: id, url: url)
        #expect(player.playingTrackID == id)
        #expect(player.isPlaying)
        #expect(player.activeTrackID == id)
        #expect(audio.isPlaying)
    }

    @Test func explicitTogglePlaybackWorksOnlyForActiveTrack() async throws {
        defer { try? FileManager.default.removeItem(at: url) }
        try Data().write(to: url)
        let stub = audio
        let player = AudioPreviewPlayer(progressInterval: 60) { _ in stub }
        await player.togglePlayback()
        #expect(player.activeTrackID == nil)
        #expect(stub.playCallCount == 0)

        await player.togglePreview(trackID: id, url: url)
        await player.togglePlayback()
        #expect(!player.isPlaying)
        #expect(player.activeTrackID == id)
        #expect(stub.pauseCallCount == 1)

        await player.togglePlayback()
        #expect(player.isPlaying)
        #expect(stub.isPlaying)
    }

    @Test func stopClearsPreview() async throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let player = try await startedPreview()
        audio.currentTime = 7
        player.stop()
        #expect(player.playingTrackID == nil)
        #expect(player.activeTrackID == nil)
        #expect(!player.isPlaying)
        #expect(player.currentTime == 0)
        #expect(player.duration == 0)

        await player.waitForPendingStop()
        #expect(!audio.isPlaying)
        #expect(audio.stopCallCount == 1)
    }

    @Test func missingFileClearsPreview() async throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let player = try await startedPreview()
        await player.togglePreview(trackID: UUID(), url: url.appendingPathExtension("missing"))
        await player.waitForPendingStop()
        #expect(!audio.isPlaying)
        #expect(player.playingTrackID == nil)
        #expect(player.activeTrackID == nil)
    }

    @Test func failedPlayLeavesPlayerIdle() async throws {
        defer { try? FileManager.default.removeItem(at: url) }
        try Data().write(to: url)
        let stub = audio
        stub.shouldPlay = false
        let player = AudioPreviewPlayer(progressInterval: 60) { _ in stub }
        await player.togglePreview(trackID: id, url: url)
        await player.waitForPendingStop()
        #expect(player.activeTrackID == nil)
        #expect(!player.isPlaying)
        #expect(player.duration == 0)
        #expect(player.currentTime == 0)
    }

    @Test func seekClampsToTrackBounds() async throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let player = try await startedPreview()

        await player.seek(to: 12.5)
        #expect(audio.currentTime == 12.5)
        #expect(player.currentTime == 12.5)

        await player.seek(to: -5)
        #expect(audio.currentTime == 0)
        #expect(player.currentTime == 0)

        await player.seek(to: 100)
        #expect(audio.currentTime == 30)
        #expect(player.currentTime == 30)
    }

    @Test func seekWhilePausedStaysPaused() async throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let player = try await startedPreview()
        audio.currentTime = 5
        await player.togglePlayback()
        #expect(!player.isPlaying)

        await player.seek(to: 8.3)
        #expect(!player.isPlaying)
        #expect(player.activeTrackID == id)
        #expect(player.currentTime == 8.3)
        #expect(audio.currentTime == 8.3)

        await player.togglePlayback()
        #expect(player.isPlaying)
        #expect(audio.currentTime == 8.3)
    }

    @Test func refreshProgressUpdatesTimeAndResetsAfterFinish() async throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let player = try await startedPreview()
        audio.currentTime = 9.6
        await player.refreshProgress()
        #expect(player.currentTime == 9.6)
        #expect(player.duration == 30)
        #expect(player.isPlaying)

        // Имитируем естественное окончание: AVAudioPlayer остановился и вернул время на ноль.
        audio.isPlaying = false
        audio.currentTime = 0
        await player.refreshProgress()
        #expect(!player.isPlaying)
        #expect(player.playingTrackID == nil)
        #expect(player.activeTrackID == id)
        #expect(player.currentTime == 0)
        #expect(player.duration == 30)
    }

    @Test func finishedTrackCanRestartFromBeginning() async throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let player = try await startedPreview()
        audio.isPlaying = false
        audio.currentTime = 0
        await player.refreshProgress()
        let playsBeforeRestart = audio.playCallCount

        await player.togglePlayback()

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
        let stub = AudioStub()
        stub.duration = 30
        let player = AudioPreviewPlayer(progressInterval: 0.01) { _ in stub }
        await player.togglePreview(trackID: id, url: url)
        stub.currentTime = 7.5

        try await Task.sleep(for: .milliseconds(120))

        #expect(player.currentTime == 7.5)
        #expect(player.isPlaying)
        player.stop()
        await player.waitForPendingStop()
    }

    @Test(.enabled(if: !ProcessInfo.processInfo.isiOSAppOnMac))
    func realAudioPlayerStartsPausesSeeksAndStops() async throws {
        let fileURL = try #require(Bundle.main.url(forResource: "music", withExtension: "mp3"))
        let trackID = UUID()
        let player = AudioPreviewPlayer()

        await player.togglePreview(trackID: trackID, url: fileURL)

        #expect(player.activeTrackID == trackID)
        #expect(player.isPlaying)
        #expect(player.duration > 0)

        await player.togglePlayback()
        #expect(!player.isPlaying)
        #expect(player.activeTrackID == trackID)

        await player.togglePlayback()
        #expect(player.isPlaying)

        let target = min(1, player.duration / 2)
        await player.seek(to: target)
        #expect(abs(player.currentTime - target) < 0.25)

        player.stop()
        #expect(!player.isPlaying)
        #expect(player.activeTrackID == nil)
        #expect(player.currentTime == 0)
        await player.waitForPendingStop()
    }
}
