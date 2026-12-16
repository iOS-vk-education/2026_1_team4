//
//  MediaLoading.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation
import PhotosUI
import SwiftUI

/// Результат загрузки выбора галереи в временные файлы.
/// Файл жив в staging-директории загрузчика; хранилище копирует его
/// и освобождает staging через `MediaLoading.clearStagedFiles()`.
struct LoadedMediaItem {
    let fileURL: URL
    let suggestedFilename: String
    let isVideo: Bool
    let duration: TimeInterval?

    init(fileURL: URL, suggestedFilename: String, isVideo: Bool, duration: TimeInterval? = nil) {
        self.fileURL = fileURL
        self.suggestedFilename = suggestedFilename
        self.isVideo = isVideo
        self.duration = duration
    }
}

/// Загружает выбранные в PhotosPicker медиа в файлы, готовые к копированию.
@MainActor
protocol MediaLoading {
    func load(items: [PhotosPickerItem]) async throws -> [LoadedMediaItem]
    /// Удаляет staging-файлы после импорта; идемпотентна.
    func clearStagedFiles()
}