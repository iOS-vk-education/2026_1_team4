import Foundation
import Testing
@testable import VK_PetProject_MusicPlayer

@MainActor
@Suite("Прослушивание музыки в воспоминании")
struct MemoryPreviewPlaybackTests {
    private struct PlaybackFailure: Error {}

    private final class AudioStub: PreviewAudio, @unchecked Sendable {
        private let lock = NSLock()
        private var _isPlaying = false
        private var _currentTime: TimeInterval = 0
        private var _duration: TimeInterval = 30
        private var _playCallCount = 0
        private var _stopCallCount = 0

        var isPlaying: Bool {
            get { lock.withLock { _isPlaying } }
        }

        var currentTime: TimeInterval {
            get { lock.withLock { _currentTime } }
            set { lock.withLock { _currentTime = newValue } }
        }

        var duration: TimeInterval {
            get { lock.withLock { _duration } }
        }

        var playCallCount: Int {
            get { lock.withLock { _playCallCount } }
        }

        var stopCallCount: Int {
            get { lock.withLock { _stopCallCount } }
        }

        func play() -> Bool {
            lock.withLock {
                _playCallCount += 1
                _isPlaying = true
                return true
            }
        }

        func pause() {
            lock.withLock { _isPlaying = false }
        }

        func stop() {
            lock.withLock {
                _stopCallCount += 1
                _isPlaying = false
                _currentTime = 0
            }
        }
    }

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

    private func makeViewModel(engine: AudioPlayerEngine? = nil) -> MemoryDetailViewModel {
        MemoryDetailViewModel(
            memoryID: UUID(),
            archiveService: MemoryArchiveServiceMock(),
            mediaLoader: PhotosMediaLoaderMock(),
            trackLibrary: TrackLibraryServiceMock(result: .success([]), delay: .zero),
            network: NetworkServiceMock(),
            audioDownloader: MusicPreviewDownloaderMock(),
            localPreviewEngine: engine
        )
    }

    private func makeTemporaryAudioFile() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("MemoryPreview-\(UUID().uuidString).m4a")
        try Data("preview audio".utf8).write(to: url)
        return url
    }

    private func waitUntil(_ condition: @escaping @MainActor () -> Bool) async -> Bool {
        for _ in 0..<100 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return condition()
    }

    @Test func localPreviewStartsAndRepeatedTapStopsIt() async throws {
        let fileURL = try makeTemporaryAudioFile()
        defer { try? FileManager.default.removeItem(at: fileURL) }
        let stub = AudioStub()
        let engine = AudioPlayerEngine { _ in stub }
        let model = makeViewModel(engine: engine)

        await model.togglePreviewPlayback(url: fileURL)

        #expect(model.playingPreviewURL == fileURL)
        #expect(model.errorMessage == nil)
        #expect(stub.isPlaying)
        #expect(stub.playCallCount == 1)

        await model.togglePreviewPlayback(url: fileURL)

        #expect(model.playingPreviewURL == nil)
        #expect(await waitUntil { !stub.isPlaying })
        #expect(stub.stopCallCount == 1)
    }

    @Test func switchingPreviewStopsPreviousTrack() async throws {
        let firstURL = try makeTemporaryAudioFile()
        let secondURL = try makeTemporaryAudioFile()
        defer {
            try? FileManager.default.removeItem(at: firstURL)
            try? FileManager.default.removeItem(at: secondURL)
        }
        let first = AudioStub()
        let second = AudioStub()
        let queue = AudioQueue([first, second])
        let engine = AudioPlayerEngine { _ in queue.next() }
        let model = makeViewModel(engine: engine)

        await model.togglePreviewPlayback(url: firstURL)
        #expect(model.playingPreviewURL == firstURL)
        #expect(first.isPlaying)

        await model.togglePreviewPlayback(url: secondURL)
        #expect(model.playingPreviewURL == secondURL)
        #expect(!first.isPlaying)
        #expect(second.isPlaying)
        #expect(second.playCallCount == 1)
    }

    @Test func failedLocalPreviewShowsErrorAndClearsPlayingState() async throws {
        let fileURL = try makeTemporaryAudioFile()
        defer { try? FileManager.default.removeItem(at: fileURL) }
        let engine = AudioPlayerEngine { _ in throw PlaybackFailure() }
        let model = makeViewModel(engine: engine)

        await model.togglePreviewPlayback(url: fileURL)

        #expect(model.errorMessage == "Не удалось воспроизвести файл.")
        #expect(model.playingPreviewURL == nil)
    }

    @Test func realLocalPreviewStartsAndStopsOffMainThread() async throws {
        let fileURL = try #require(Bundle.main.url(forResource: "music", withExtension: "mp3"))
        let model = makeViewModel()

        await model.togglePreviewPlayback(url: fileURL)
        #expect(model.playingPreviewURL == fileURL)
        #expect(model.errorMessage == nil)

        await model.togglePreviewPlayback(url: fileURL)
        #expect(model.playingPreviewURL == nil)
        // Даём фоновому актору завершить освобождение аудиооборудования до конца теста.
        try await Task.sleep(for: .milliseconds(50))
    }
}
