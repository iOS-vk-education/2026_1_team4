import AVFoundation
import Testing
import UIKit
@testable import VK_PetProject_MusicPlayer

@MainActor
struct VideoPostcardTests {
    private func render(music: URL?, to output: URL) async throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 128, height: 128)).image { context in
            UIColor.blue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 128, height: 128))
        }
        try await AVFoundationVideoComposer().composeVideo(
            sceneImages: [image], musicFileURL: music, outputURL: output, secondsPerScene: 3
        )
    }

    @Test("В готовом MP4 есть изображение и слышимый звук, музыка обрезана по длине сцены")
    func soundtrack() async throws {
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).mp4")
        defer { try? FileManager.default.removeItem(at: output) }
        let music = try #require(Bundle.main.url(forResource: "music", withExtension: "mp3"))
        try await render(music: music, to: output)
        let asset = AVURLAsset(url: output)
        let videos = try await asset.loadTracks(withMediaType: .video)
        let audios = try await asset.loadTracks(withMediaType: .audio)
        let duration = try await asset.load(.duration)
        #expect(videos.count == 1)
        #expect(audios.count == 1)
        #expect(abs(duration.seconds - 3) < 0.1)
        let audio = try AVAudioFile(forReading: output)
        let samples = try #require(AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: 160000))
        try audio.read(into: samples)
        let channel = try #require(samples.floatChannelData?[0])
        #expect(UnsafeBufferPointer(start: channel, count: Int(samples.frameLength)).contains { abs($0) > 0.001 })
    }

    @Test("Без выбора музыки экспорт тихий, при потере файла экспорт завершается ошибкой")
    func missingAudio() async throws {
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).mp4")
        defer { try? FileManager.default.removeItem(at: output) }
        await #expect(throws: (any Error).self) {
            try await render(music: output.deletingPathExtension().appendingPathExtension("m4a"), to: output)
        }
        #expect(!FileManager.default.fileExists(atPath: output.path))
        try await render(music: nil, to: output)
        let audio = try await AVURLAsset(url: output).loadTracks(withMediaType: .audio)
        #expect(audio.isEmpty)
    }
}
