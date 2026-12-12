//
//  VideoComposer.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import AVFoundation
import UIKit

/// Компоновка видео-открытки: статичные кадры-сцены + музыкальная дорожка.
protocol VideoComposer {
    /// Собирает mp4 в `outputURL`: каждая сцена показывается `secondsPerScene` секунд.
    /// Если `musicFileURL` nil или файл отсутствует — видео без звука.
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
    private static let framesPerSecond: Int32 = 10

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
        try writeSilentVideo(frames: sceneImages, size: size, secondsPerScene: secondsPerScene, to: silentURL)

        // Проход 2: экспорт с музыкальным миксом. Если микс не удался
        // (битый аудиофайл, ограничение пресета) — отдаём тихое видео,
        // а не пустую ошибку: главное, чтобы файл открытки собрался.
        do {
            try await exportWithMusic(from: silentURL, musicFileURL: musicFileURL, to: outputURL)
            try? FileManager.default.removeItem(at: silentURL)
        } catch {
            try? FileManager.default.removeItem(at: outputURL)
            try FileManager.default.moveItem(at: silentURL, to: outputURL)
        }
    }

    // MARK: - Проход 1: запись кадров

    private func writeSilentVideo(
        frames: [UIImage],
        size: CGSize,
        secondsPerScene: Double,
        to url: URL
    ) throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: Int(size.width),
                AVVideoHeightKey: Int(size.height),
            ]
        )
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
                kCVPixelBufferWidthKey as String: Int(size.width),
                kCVPixelBufferHeightKey as String: Int(size.height),
            ]
        )
        writer.add(input)

        guard writer.startWriting() else {
            throw VideoComposerError.writerFailed(
                writer.error?.localizedDescription ?? "неизвестная ошибка"
            )
        }
        writer.startSession(atSourceTime: .zero)

        let framesPerScene = max(1, Int((secondsPerScene * Double(Self.framesPerSecond)).rounded()))
        var frameIndex: Int64 = 0

        for image in frames {
            guard let buffer = Self.pixelBuffer(from: image, size: size) else {
                throw VideoComposerError.writerFailed("не удалось создать буфер кадра")
            }
            for _ in 0..<framesPerScene {
                while !input.isReadyForMoreMediaData {
                    Thread.sleep(forTimeInterval: 0.005)
                }
                adaptor.append(buffer, withPresentationTime: CMTime(value: frameIndex, timescale: Self.framesPerSecond))
                frameIndex += 1
            }
        }

        input.markAsFinished()
        let finishSemaphore = DispatchSemaphore(value: 0)
        writer.finishWriting {
            finishSemaphore.signal()
        }
        finishSemaphore.wait()

        guard writer.status == .completed else {
            throw VideoComposerError.writerFailed(
                writer.error?.localizedDescription ?? "неизвестная ошибка"
            )
        }
    }

    private static func pixelBuffer(from image: UIImage, size: CGSize) -> CVPixelBuffer? {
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
        musicFileURL: URL?,
        to outputURL: URL
    ) async throws {
        guard let session = AVAssetExportSession(
            asset: AVURLAsset(url: silentURL),
            presetName: AVAssetExportPresetHighestQuality
        ) else {
            throw VideoComposerError.exportFailed("сессия экспорта недоступна")
        }
        session.outputURL = outputURL
        session.outputFileType = .mp4
        session.shouldOptimizeForNetworkUse = true
        session.audioMix = await Self.makeAudioMix(musicFileURL: musicFileURL)

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            session.exportAsynchronously {
                switch session.status {
                case .completed:
                    continuation.resume()
                case .failed, .cancelled:
                    continuation.resume(
                        throwing: VideoComposerError.exportFailed(
                            session.error?.localizedDescription ?? "неизвестная ошибка"
                        )
                    )
                default:
                    continuation.resume(
                        throwing: VideoComposerError.exportFailed("экспорт не завершился")
                    )
                }
            }
        }
    }

    private static func makeAudioMix(musicFileURL: URL?) async -> AVMutableAudioMix? {
        guard let musicFileURL,
              FileManager.default.fileExists(atPath: musicFileURL.path)
        else { return nil }

        let musicAsset = AVURLAsset(url: musicFileURL)
        guard let duration = try? await musicAsset.load(.duration),
              duration.isValid, duration > .zero,
              let musicTrack = try? await musicAsset.loadTracks(withMediaType: .audio).first
        else { return nil }

        let composition = AVMutableComposition()
        guard let compositionTrack = composition.addMutableTrack(
            withMediaType: .audio,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ),
        (try? compositionTrack.insertTimeRange(
            CMTimeRange(start: .zero, duration: duration),
            of: musicTrack,
            at: .zero
        )) != nil
        else { return nil }

        let parameters = AVMutableAudioMixInputParameters(track: compositionTrack)
        parameters.setVolume(1, at: .zero)
        let mix = AVMutableAudioMix()
        mix.inputParameters = [parameters]
        return mix
    }
}