//
//  VideoComposer.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import AVFoundation
import UIKit

struct VideoScene {
    let background: UIImage
    var clip: Clip?
    var photoDuration: Double = 3

    struct Clip {
        let url: URL
        let item: MemoryMediaItem
        let frame: CGRect
        let rotation: Double
    }
}

protocol VideoComposer {
    func composeTimeline(_ scenes: [VideoScene], soundtrack: [ResolvedMusic], output: URL) async throws
    func composeTimeline(_ scenes: [VideoScene], music: URL?, output: URL) async throws

    /// Собирает mp4 в `outputURL`: каждая сцена показывается `secondsPerScene` секунд.
    /// Если `musicFileURL` nil — видео без звука.
    func composeVideo(
        sceneImages: [UIImage],
        musicFileURL: URL?,
        outputURL: URL,
        secondsPerScene: Double
    ) async throws
}

enum VideoComposerError: LocalizedError {
    case noScenes
    case writerFailed(String)
    case exportFailed(String)

    var errorDescription: String? {
        switch self {
        case .noScenes:
            return "Нет кадров для видео."
        case .writerFailed(let message):
            return "Не удалось записать видео: \(message)"
        case .exportFailed(let message):
            return "Не удалось собрать видео: \(message)"
        }
    }
}

/// MVP-реализация на AVFoundation: два прохода.
/// shortcut: кадры статичные, без Ken Burns и кроссфейдов; апгрейд — AVMutableVideoComposition с инструкциями анимации.
final class AVFoundationVideoComposer: VideoComposer {
    nonisolated static let framesPerSecond: Int32 = 10

    func composeVideo(
        sceneImages: [UIImage],
        musicFileURL: URL?,
        outputURL: URL,
        secondsPerScene: Double
    ) async throws {
        guard let firstImage = sceneImages.first, let firstCGImage = firstImage.cgImage else {
            throw VideoComposerError.noScenes
        }
        let size = CGSize(width: firstCGImage.width, height: firstCGImage.height)

        // Проход 1: тихое видео из статичных кадров.
        let silentURL = outputURL.deletingLastPathComponent()
            .appendingPathComponent("silent-\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: silentURL) }
        try await Self.writeSilentVideo(frames: sceneImages, size: size, secondsPerScene: secondsPerScene, to: silentURL)

        guard let musicFileURL else {
            try FileManager.default.moveItem(at: silentURL, to: outputURL)
            return
        }

        let stagedURL = silentURL.deletingLastPathComponent().appendingPathComponent("\(UUID()).mp4")
        defer { try? FileManager.default.removeItem(at: stagedURL) }
        try await exportWithMusic(from: silentURL, musicFileURL: musicFileURL, to: stagedURL)
        let result = AVURLAsset(url: stagedURL)
        guard try await !result.loadTracks(withMediaType: .audio).isEmpty else {
            throw VideoComposerError.exportFailed("в видео отсутствует звуковая дорожка")
        }
        try FileManager.default.moveItem(at: stagedURL, to: outputURL)
    }

    // MARK: - Проход 1: запись кадров

    @concurrent
    static func writeSilentVideo(
        frames: [UIImage],
        size: CGSize,
        secondsPerScene: Double,
        to url: URL
    ) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: Int(size.width),
                AVVideoHeightKey: Int(size.height),
            ]
        )
        let receiver = writer.inputPixelBufferReceiver(for: input, pixelBufferAttributes: nil)
        do {
            try writer.start()
        } catch {
            throw VideoComposerError.writerFailed(error.localizedDescription)
        }
        writer.startSession(atSourceTime: .zero)

        let framesPerScene = max(1, Int((secondsPerScene * Double(Self.framesPerSecond)).rounded()))
        var frameIndex: Int64 = 0

        for image in frames {
            guard let buffer = Self.pixelBuffer(from: image, size: size) else {
                throw VideoComposerError.writerFailed("не удалось создать буфер кадра")
            }
            let frame = CVReadOnlyPixelBuffer(unsafeBuffer: buffer)
            for _ in 0..<framesPerScene {
                try Task.checkCancellation()
                let time = CMTime(value: frameIndex, timescale: Self.framesPerSecond)
                do {
                    try await receiver.append(frame, with: time)
                } catch {
                    throw VideoComposerError.writerFailed(error.localizedDescription)
                }
                frameIndex += 1
            }
        }

        writer.endSession(atSourceTime: CMTime(value: frameIndex, timescale: Self.framesPerSecond))
        receiver.finish()
        await writer.finishWriting()

        guard writer.status == .completed else {
            throw VideoComposerError.writerFailed(
                writer.error?.localizedDescription ?? "неизвестная ошибка"
            )
        }
    }

    nonisolated private static func pixelBuffer(from image: UIImage, size: CGSize) -> CVPixelBuffer? {
        var buffer: CVPixelBuffer?
        let attributes: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true,
        ]
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            Int(size.width),
            Int(size.height),
            kCVPixelFormatType_32BGRA,
            attributes as CFDictionary,
            &buffer
        )
        guard status == kCVReturnSuccess, let buffer else { return nil }

        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }

        guard let baseAddress = CVPixelBufferGetBaseAddress(buffer),
              let context = CGContext(
                  data: baseAddress,
                  width: Int(size.width),
                  height: Int(size.height),
                  bitsPerComponent: 8,
                  bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                  space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
                      | CGBitmapInfo.byteOrder32Little.rawValue
              ),
              let cgImage = image.cgImage
        else { return nil }

        // Заполнение кадра с сохранением пропорций и центровкой.
        let scale = max(
            size.width / CGFloat(cgImage.width),
            size.height / CGFloat(cgImage.height)
        )
        let drawnSize = CGSize(
            width: CGFloat(cgImage.width) * scale,
            height: CGFloat(cgImage.height) * scale
        )
        let rect = CGRect(
            x: (size.width - drawnSize.width) / 2,
            y: (size.height - drawnSize.height) / 2,
            width: drawnSize.width,
            height: drawnSize.height
        )
        context.draw(cgImage, in: rect)
        return buffer
    }

    // MARK: - Проход 2: экспорт с музыкой

    private func exportWithMusic(
        from silentURL: URL,
        musicFileURL: URL,
        to outputURL: URL
    ) async throws {
        let video = AVURLAsset(url: silentURL)
        let music = AVURLAsset(url: musicFileURL)
        let composition = AVMutableComposition()
        guard let sourceVideo = try await video.loadTracks(withMediaType: .video).first,
              let sourceAudio = try await music.loadTracks(withMediaType: .audio).first,
              let picture = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              let sound = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw VideoComposerError.exportFailed("не удалось открыть дорожки") }

        let videoRange = try await sourceVideo.load(.timeRange)
        let audioRange = try await sourceAudio.load(.timeRange)
        let duration = min(videoRange.duration, audioRange.duration)
        guard duration.isNumeric, duration > .zero else {
            throw VideoComposerError.exportFailed("пустая дорожка")
        }
        try picture.insertTimeRange(videoRange, of: sourceVideo, at: .zero)
        try sound.insertTimeRange(CMTimeRange(start: audioRange.start, duration: duration), of: sourceAudio, at: .zero)

        guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw VideoComposerError.exportFailed("сессия экспорта недоступна")
        }
        do {
            try await session.export(to: outputURL, as: .mp4)
        } catch {
            throw VideoComposerError.exportFailed(error.localizedDescription)
        }
    }
}
