import AVFoundation
import UIKit

extension AVFoundationVideoComposer {
    func composeTimeline(_ scenes: [VideoScene], music: URL?, output: URL) async throws {
        let frames = scenes.map(\.background)
        guard scenes.contains(where: { $0.clip != nil }) else {
            try await composeVideo(sceneImages: frames, musicFileURL: music, outputURL: output, secondsPerScene: 3)
            return
        }
        guard let image = frames.first?.cgImage else { throw VideoComposerError.noScenes }
        let size = CGSize(width: image.width, height: image.height)
        let temp = output.deletingLastPathComponent().appendingPathComponent("\(UUID()).mp4")
        defer { try? FileManager.default.removeItem(at: temp) }
        // Каждому фону отводится секунда в исходном файле. На таймлайне растягиваем
        // её до длины фотографии или выбранного отрезка клипа.
        try await Self.writeSilentVideo(frames: frames, size: size, secondsPerScene: 1, to: temp)
        let backgrounds = AVURLAsset(url: temp)
        let composition = AVMutableComposition()
        guard let source = try await backgrounds.loadTracks(withMediaType: .video).first,
              let base = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              let clips = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              let audio = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw VideoComposerError.noScenes }

        let frameDuration = CMTime(value: 1, timescale: 30)
        var cursor = CMTime.zero
        var instructions: [AVVideoCompositionInstruction] = []
        let background = AVVideoCompositionLayerInstruction(configuration: .init(assetTrack: base))
        for (index, scene) in scenes.enumerated() {
            try Task.checkCancellation()
            var duration = CMTime(seconds: 3, preferredTimescale: 600)
            var layers = [background]
            if let clip = scene.clip {
                let asset = AVURLAsset(url: clip.url)
                guard let track = try await asset.loadTracks(withMediaType: .video).first else {
                    throw VideoComposerError.exportFailed("В клипе нет видеодорожки.")
                }
                let available = try await track.load(.timeRange)
                guard let selection = clip.item.playbackRange(duration: available.duration.seconds) else {
                    throw VideoComposerError.exportFailed("Проверьте границы клипа.")
                }
                let start = available.start + CMTime(seconds: selection.lowerBound, preferredTimescale: 60000)
                let end = min(available.end, available.start + CMTime(seconds: selection.upperBound, preferredTimescale: 60000))
                let range = CMTimeRange(start: start, end: end)
                duration = range.duration
                try clips.insertTimeRange(range, of: track, at: cursor)
                if music == nil, let sound = try await asset.loadTracks(withMediaType: .audio).first {
                    let overlap = range.intersection(try await sound.load(.timeRange))
                    if !overlap.isEmpty && overlap.isValid {
                        try audio.insertTimeRange(overlap, of: sound, at: cursor + (overlap.start - start))
                    }
                }
                let natural = try await track.load(.naturalSize)
                let orientation = try await track.load(.preferredTransform)
                let bounds = CGRect(origin: .zero, size: natural).applying(orientation)
                let scale = min(clip.frame.width / bounds.width, clip.frame.height / bounds.height)
                let transform = orientation
                    .concatenating(CGAffineTransform(translationX: -bounds.midX, y: -bounds.midY))
                    .concatenating(CGAffineTransform(scaleX: scale, y: scale))
                    .concatenating(CGAffineTransform(rotationAngle: clip.rotation * .pi / 180))
                    .concatenating(CGAffineTransform(translationX: clip.frame.midX, y: clip.frame.midY))
                var layer = AVVideoCompositionLayerInstruction.Configuration(assetTrack: clips)
                layer.setTransform(transform, at: cursor)
                layers.insert(AVVideoCompositionLayerInstruction(configuration: layer), at: 0)
            }
            let second = CMTime(value: 1, timescale: 1)
            let slice = CMTimeRange(start: CMTime(value: Int64(index), timescale: 1), duration: second)
            try base.insertTimeRange(slice, of: source, at: cursor)
            // Экспорт заканчивается через один кадр после последней метки времени.
            // Отводим последнему кадру фона ровно 1/30 с даже при растяжении сцены.
            let lastSample = CMTime(value: 1, timescale: Self.framesPerSecond)
            if duration > frameDuration {
                base.scaleTimeRange(CMTimeRange(start: cursor + (second - lastSample), duration: lastSample),
                                    toDuration: frameDuration)
                base.scaleTimeRange(CMTimeRange(start: cursor, duration: second - lastSample),
                                    toDuration: duration - frameDuration)
            } else {
                base.scaleTimeRange(CMTimeRange(start: cursor, duration: second), toDuration: duration)
            }
            let range = CMTimeRange(start: cursor, duration: duration)
            let instruction = AVVideoCompositionInstruction.Configuration(layerInstructions: layers, timeRange: range)
            instructions.append(AVVideoCompositionInstruction(configuration: instruction))
            cursor = range.end
        }

        if let music {
            let asset = AVURLAsset(url: music)
            guard let track = try await asset.loadTracks(withMediaType: .audio).first else {
                throw VideoComposerError.exportFailed("Нет звуковой дорожки.")
            }
            let range = try await track.load(.timeRange)
            try audio.insertTimeRange(CMTimeRange(start: range.start, duration: min(cursor, range.duration)), of: track, at: .zero)
        }
        guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw VideoComposerError.exportFailed("Не удалось создать сессию экспорта.")
        }
        let config = AVVideoComposition.Configuration(
            frameDuration: frameDuration,
            instructions: instructions,
            renderSize: size
        )
        session.videoComposition = AVVideoComposition(configuration: config)
        try await session.export(to: output, as: .mp4)
    }
}
