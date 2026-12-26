import AVFoundation
import Testing
import UIKit
@testable import VK_PetProject_MusicPlayer

@MainActor
struct VideoPostcardTests {
    @Test("Запись двух сцен сохраняет полную длительность последней сцены")
    func twoSilentScenes() async throws {
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).mp4")
        defer { try? FileManager.default.removeItem(at: output) }
        let size = CGSize(width: 128, height: 128)
        let images = [UIColor.red, .blue].map { color in
            UIGraphicsImageRenderer(size: size).image { context in
                color.setFill()
                context.fill(CGRect(origin: .zero, size: size))
            }
        }
        try await AVFoundationVideoComposer.writeSilentVideo(
            frames: images, size: size, secondsPerScene: 1, to: output
        )
        let duration = try await AVURLAsset(url: output).load(.duration)
        #expect(abs(duration.seconds - 2) < 0.001)
    }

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

    private func tone(_ frequency: Double, seconds: Double, to url: URL) throws {
        let rate = 44100.0
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1))
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        let count = Int(rate * seconds)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)))
        buffer.frameLength = buffer.frameCapacity
        let samples = try #require(buffer.floatChannelData?[0])
        for i in 0..<count {
            samples[i] = Float(0.5 * sin(2 * .pi * frequency * Double(i) / rate))
        }
        try file.write(from: buffer)
    }

    @Test("Переходы в MP4: смещение, длина фотографий и тишина после короткой записи",
          arguments: MusicTransition.allCases)
    func mixedSoundtrack(_ transition: MusicTransition) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let first = root.appendingPathExtension("wav")
        let second = root.appendingPathExtension("second.wav")
        let output = root.appendingPathExtension("mp4")
        defer { for url in [first, second, output] { try? FileManager.default.removeItem(at: url) } }
        try tone(440, seconds: 4, to: first)
        try tone(880, seconds: 2, to: second)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        }
        let scenes = [0.5, 1.5, 2, 0.5].map { VideoScene(background: image, photoDuration: $0) }
        let a = MusicClip(music: .local(trackID: UUID()), first: 0, last: 1, transition: transition)
        let b = MusicClip(music: .local(trackID: UUID()), first: 2, last: 2, offset: 1, transition: .cut)
        let c = MusicClip(music: .local(trackID: UUID()), first: 3, last: 3)
        let music = [ResolvedMusic(clip: c, url: first), ResolvedMusic(clip: a, url: first),
                     ResolvedMusic(clip: b, url: second)]
        try await AVFoundationVideoComposer().composeTimeline(scenes, soundtrack: music, output: output)
        let duration = try await AVURLAsset(url: output).load(.duration)
        #expect(abs(duration.seconds - 4.5) < 0.1)

        let audio = try AVAudioFile(forReading: output)
        let rate = audio.processingFormat.sampleRate
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: audio.processingFormat,
                                                   frameCapacity: AVAudioFrameCount(5 * rate)))
        try audio.read(into: buffer)
        let samples = try #require(buffer.floatChannelData?[0])
        try #require(Double(buffer.frameLength) > 4.4 * rate)
        // Измеряем амплитуду каждого тона независимо от фазы после кодирования AAC.
        func amplitude(_ frequency: Double, at time: Double) -> Double {
            let count = Int(rate / 10)
            var x = 0.0, y = 0.0
            for i in 0..<count {
                let phase = 2 * Double.pi * frequency * Double(i) / rate
                let sample = Double(samples[Int(time * rate) + i])
                x += sample * cos(phase)
                y += sample * sin(phase)
            }
            return 2 * hypot(x, y) / Double(count)
        }
        let level = amplitude(440, at: 0.2)
        #expect(level > 0.1)
        let preroll = amplitude(880, at: 1.45) / level
        #expect(abs(preroll - (transition == .crossfade ? 0.5 : 0)) < 0.15)
        let middle = amplitude(440, at: 1.45) / level
        #expect(abs(middle - (transition == .cut ? 1 : 0.5)) < 0.15)
        let incoming = amplitude(880, at: 2.45) / level
        #expect(abs(incoming - (transition == .fade ? 0.5 : 1)) < 0.15)
        #expect(amplitude(880, at: 3.4) < 0.02)
        #expect(amplitude(440, at: 4.2) > 0.1)
    }
}
