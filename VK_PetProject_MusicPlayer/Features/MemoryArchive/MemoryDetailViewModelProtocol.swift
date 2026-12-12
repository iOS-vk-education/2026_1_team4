//
//  MemoryDetailViewModelProtocol.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation
import PhotosUI
import SwiftUI
import Combine

@MainActor
protocol MemoryDetailViewModelProtocol: ObservableObject, AnyObject {
    var memory: Memory? { get }
    /// Готовая к показу ошибка: загрузка, импорт медиа или сохранение порядка.
    var errorMessage: String? { get }
    /// Корень хранилища — для вычисления абсолютных путей файлов для вью.
    var storageRootURL: URL { get }

    func load() async
    /// Обрабатывает выбор PhotosPicker; пустой выбор (отмена) — no-op.
    func handleMediaSelection(_ items: [PhotosPickerItem]) async
    /// Импортирует загруженные медиа в воспоминание; тестируемая точка без PhotosPicker.
    func importMedia(_ loaded: [LoadedMediaItem]) async
    func removeMedia(_ item: MemoryMediaItem) async
    /// Переставляет фото и сохраняет новый порядок (файлы не двигаются).
    func movePhoto(from source: IndexSet, to destination: Int) async
    /// Переставляет видео и сохраняет новый порядок (файлы не двигаются).
    func moveVideo(from source: IndexSet, to destination: Int) async
    func dismissError()
}