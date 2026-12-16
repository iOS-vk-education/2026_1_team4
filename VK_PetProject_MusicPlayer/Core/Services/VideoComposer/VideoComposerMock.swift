//
//  VideoComposerMock.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation
import UIKit

/// Мок компоновщика видео: фиксирует вызовы, по умолчанию пишет файл-заглушку.
@MainActor
final class VideoComposerMock: VideoComposer {
    struct Call {
        let sceneCount: Int
        let musicFileURL: URL?
        let outputURL: URL
        let secondsPerScene: Double
    }

    private(set) var calls: [Call] = []
    /// Ошибка, которую вернёт `composeVideo` (по умолчанию nil).
    var error: VideoComposerError?

    func composeVideo(
        sceneImages: [UIImage],
        musicFileURL: URL?,
        outputURL: URL,
        secondsPerScene: Double
    ) async throws {
        calls.append(
            Call(
                sceneCount: sceneImages.count,
                musicFileURL: musicFileURL,
                outputURL: outputURL,
                secondsPerScene: secondsPerScene
            )
        )
        if let error {
            throw error
        }
        try Data("video".utf8).write(to: outputURL)
    }
}