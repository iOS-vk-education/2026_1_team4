//
//  PhotosMediaLoaderMock.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation
import PhotosUI
import SwiftUI

/// Мок загрузчика для тестов и превью: отдаёт заранее подготовленные файлы
/// или ошибку; файлы не читает и не копирует.
@MainActor
final class PhotosMediaLoaderMock: MediaLoading {
    enum LoadError: Error {
        case failed
    }

    var loadedItems: [LoadedMediaItem] = []
    var error: LoadError?

    private(set) var loadCallCount = 0
    private(set) var clearStagedFilesCallCount = 0

    init(loadedItems: [LoadedMediaItem] = [], error: LoadError? = nil) {
        self.loadedItems = loadedItems
        self.error = error
    }

    func load(items: [PhotosPickerItem]) async throws -> [LoadedMediaItem] {
        loadCallCount += 1
        if let error { throw error }
        // Пустой выбор (отмена в пикере) — галерея ничего не отдаёт.
        guard !items.isEmpty else { return [] }
        return loadedItems
    }

    func clearStagedFiles() {
        clearStagedFilesCallCount += 1
    }
}