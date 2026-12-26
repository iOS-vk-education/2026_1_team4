//
//  PostcardEditorViewModelProtocol.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import SwiftUI

/// Состояние и действия редактора фотооткрыток.
@MainActor
protocol PostcardEditorViewModelProtocol: ObservableObject, AnyObject {
    var memory: Memory? { get }
    var errorMessage: String? { get }

    var template: PostcardTemplate { get }
    var aspectRatio: PostcardAspectRatio { get }
    var photoItem: MemoryMediaItem? { get }
    var fontChoice: PostcardFontChoice { get }
    var textColor: Color { get }
    var placement: PostcardTextPlacement { get }

    var title: String { get }
    var caption: String { get }
    var eventDate: Date? { get }

    var isExporting: Bool { get }
    /// Путь к последнему успешно экспортированному файлу (relativePath).
    var exportedFileRelativePath: String? { get }

    var isGeneratingVideo: Bool { get }
    /// Относительный путь к последнему сгенерированному видео-открытке.
    var generatedVideoRelativePath: String? { get }
    /// Полный URL сгенерированного видео (для ShareLink).
    var generatedVideoFileURL: URL? { get }
    /// Строка «название — исполнитель» из метаданных музыки; nil, если музыки нет.
    var musicLine: String? { get }

    var canvasSize: CGSize { get }
    var renderState: PostcardRenderState { get }

    func makePreset(name: String) async throws -> PostcardPreset
    func applyPreset(_ preset: PostcardPreset) async throws -> String?
    func load() async
    func titleChanged(_ text: String)
    func captionChanged(_ text: String)
    func eventDateChanged(_ date: Date?)
    func selectTemplate(_ template: PostcardTemplate)
    func selectAspectRatio(_ ratio: PostcardAspectRatio)
    func selectPhoto(_ item: MemoryMediaItem?) async
    /// Полный URL файла фотографии в хранилище воспоминаний.
    func photoFileURL(_ item: MemoryMediaItem) -> URL
    func selectFont(_ choice: PostcardFontChoice)
    func selectTextColor(_ color: Color)
    func selectPlacement(_ placement: PostcardTextPlacement)
    func exportPostcard() async
    func generateVideo() async
    func dismissError()
}