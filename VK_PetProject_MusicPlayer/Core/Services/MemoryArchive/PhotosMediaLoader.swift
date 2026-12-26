//
//  PhotosMediaLoader.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation
import PhotosUI
import SwiftUI
import AVFoundation
import UniformTypeIdentifiers

/// Реальный загрузчик: PhotosPicker-элементы → временные файлы в staging-директории.
/// Файл picker-а недолговечен (живёт ограниченное время после загрузки),
/// поэтому каждая запись сразу копируется в свою staging-папку.
@MainActor
final class PhotosMediaLoader: MediaLoading {
    private let stagingDirectory: URL

    init(stagingDirectory: URL = FileManager.default.temporaryDirectory
        .appendingPathComponent("PulseMediaStaging", isDirectory: true)) {
        self.stagingDirectory = stagingDirectory
    }

    func load(items: [PhotosPickerItem]) async throws -> [LoadedMediaItem] {
        var loaded: [LoadedMediaItem] = []
        loaded.reserveCapacity(items.count)
        do {
            for item in items {
                loaded.append(try await load(item: item))
            }
        } catch {
            // Частичный импорт не оставляем: хранилище не вызывалось, staging чистим.
            clearStagedFiles()
            throw error
        }
        return loaded
    }

    func clearStagedFiles() {
        try? FileManager.default.removeItem(at: stagingDirectory)
    }

    private func load(item: PhotosPickerItem) async throws -> LoadedMediaItem {
        let isVideo = item.supportedContentTypes.contains { $0.conforms(to: .movie) }
        // В SDK iOS 27 у PhotosPickerItem остался только loadTransferable;
        // loadFileRepresentation(forContentTypeIdentifier:) там больше нет.
        guard let data = try await item.loadTransferable(type: Data.self) else {
            throw PhotosMediaLoaderError.failed
        }

        // Файл живёт в staging до импорта; хранилище скопирует его к себе.
        let fileExtension = item.supportedContentTypes.first?.preferredFilenameExtension
            ?? (isVideo ? "mov" : "jpg")
        let stagedURL = stagingDirectory.appendingPathComponent(
            UUID().uuidString + "." + fileExtension
        )
        try FileManager.default.createDirectory(
            at: stagingDirectory,
            withIntermediateDirectories: true
        )
        try data.write(to: stagedURL)

        var duration: TimeInterval?
        if isVideo {
            let asset = AVURLAsset(url: stagedURL)
            let time = try? await asset.load(.duration)
            duration = time.map(\.seconds)
        }

        return LoadedMediaItem(
            fileURL: stagedURL,
            suggestedFilename: stagedURL.lastPathComponent,
            isVideo: isVideo,
            duration: duration
        )
    }
}

/// Ошибка материализации выбора галереи.
enum PhotosMediaLoaderError: LocalizedError {
    case failed

    var errorDescription: String? {
        "Не удалось загрузить выбранные медиа из галереи"
    }
}