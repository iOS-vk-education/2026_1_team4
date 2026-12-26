import AVFoundation
import UIKit

extension AVFoundationVideoComposer {
    func composeTimeline(_ scenes: [VideoScene], music: URL?, output: URL) async throws {
        let soundtrack: [ResolvedMusic] = music.map { url in
            let clip = MusicClip(music: .local(trackID: UUID()), first: 0, last: scenes.count - 1, transition: .cut)
            return [ResolvedMusic(clip: clip, url: url)]
        } ?? []
        try await composeTimeline(scenes, soundtrack: soundtrack, output: output)
    }

    func composeTimeline(_ scenes: [VideoScene], soundtrack: [ResolvedMusic], output: URL) async throws {
        let frames = scenes.map(\.background)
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
        var boundaries = [CMTime.zero]
        var instructions: [AVVideoCompositionInstruction] = []
        let background = AVVideoCompositionLayerInstruction(configuration: .init(assetTrack: base))
        for (index, scene) in scenes.enumerated() {
            try Task.checkCancellation()
            let cursor = boundaries[index]
            var duration = CMTime(seconds: scene.photoDuration, preferredTimescale: 60000)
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
                if soundtrack.isEmpty, let sound = try await asset.loadTracks(withMediaType: .audio).first {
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
            guard duration.isNumeric, duration > .zero else {
                throw VideoComposerError.exportFailed("Проверьте длительность сцены.")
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
            boundaries.append(range.end)
        }

        if clips.segments.isEmpty { composition.removeTrack(clips) }
        if audio.segments.isEmpty { composition.removeTrack(audio) }
        let mix = try await addMusic(soundtrack, boundaries: boundaries, to: composition)
        guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw VideoComposerError.exportFailed("Не удалось создать сессию экспорта.")
        }
        let config = AVVideoComposition.Configuration(
            frameDuration: frameDuration,
            instructions: instructions,
            renderSize: size
        )
        session.videoComposition = AVVideoComposition(configuration: config)
        session.audioMix = mix
        try await session.export(to: output, as: .mp4)
    }

    private struct Segment {
        let clip: MusicClip
        // AVAssetTrack does not retain its asset until insertion in the composition.
        let asset: AVURLAsset
        let source: AVAssetTrack
        let available: CMTimeRange
        var sourceStart: CMTime
        var start: CMTime
        var end: CMTime
        var fadeIn = CMTime.zero
        var fadeOut = CMTime.zero

        mutating func transition(to next: inout Segment) {
            guard clip.last + 1 == next.clip.first, end == next.start, clip.transition != .cut else { return }
            let requested = CMTime(seconds: min(3, max(0.5, clip.fadeDuration)), preferredTimescale: 60000)
            let before = end - start - fadeIn
            let after = next.end - next.start
            if clip.transition == .crossfade {
                // В точке смены сцен всегда звучит выбранная позиция следующего трека.
                let lead = min(requested, before, next.sourceStart - next.available.start)
                let tail = min(requested - lead, after, available.end - sourceStart - (end - start))
                if lead + tail > .zero {
                    next.sourceStart = next.sourceStart - lead
                    next.start = next.start - lead
                    end = end + tail
                    fadeOut = lead + tail
                    next.fadeIn = fadeOut
                    return
                }
            }
            // Если нет запаса с обеих сторон, сводим через тишину.
            fadeOut = min(requested, before)
            next.fadeIn = min(requested, after)
        }
    }

    private func addMusic(_ soundtrack: [ResolvedMusic], boundaries: [CMTime],
                          to composition: AVMutableComposition) async throws -> AVAudioMix? {
        guard !soundtrack.isEmpty else { return nil }
        var segments: [Segment] = []
        for item in soundtrack.sorted(by: { $0.clip.first < $1.clip.first }) {
            try Task.checkCancellation()
            let clip = item.clip
            guard clip.first >= 0, clip.first <= clip.last, clip.last < boundaries.count - 1,
                  clip.offset.isFinite, clip.offset >= 0 else {
                throw VideoComposerError.exportFailed("Проверьте границы музыки.")
            }
            let asset = AVURLAsset(url: item.url)
            guard let source = try await asset.loadTracks(withMediaType: .audio).first else {
                throw VideoComposerError.exportFailed("Нет звуковой дорожки.")
            }
            let available = try await source.load(.timeRange)
            let position = available.start + CMTime(seconds: clip.offset, preferredTimescale: 60000)
            guard position < available.end else { continue }
            let start = boundaries[clip.first]
            let end = min(boundaries[clip.last + 1], start + (available.end - position))
            var segment = Segment(clip: clip, asset: asset, source: source, available: available,
                                  sourceStart: position, start: start, end: end)
            if let previous = segments.indices.last {
                segments[previous].transition(to: &segment)
            }
            segments.append(segment)
        }

        let mix = AVMutableAudioMix()
        mix.inputParameters = try segments.map { part in
            guard let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else {
                throw VideoComposerError.exportFailed("Не удалось добавить звуковую дорожку.")
            }
            let range = CMTimeRange(start: part.sourceStart, duration: part.end - part.start)
            try track.insertTimeRange(range, of: part.source, at: part.start)
            let parameters = AVMutableAudioMixInputParameters(track: track)
            if part.fadeIn > .zero {
                parameters.setVolumeRamp(fromStartVolume: 0, toEndVolume: 1,
                                         timeRange: CMTimeRange(start: part.start, duration: part.fadeIn))
            }
            if part.fadeOut > .zero {
                parameters.setVolumeRamp(fromStartVolume: 1, toEndVolume: 0,
                                         timeRange: CMTimeRange(start: part.end - part.fadeOut, duration: part.fadeOut))
            }
            return parameters
        }
        return segments.isEmpty ? nil : mix
    }
}
