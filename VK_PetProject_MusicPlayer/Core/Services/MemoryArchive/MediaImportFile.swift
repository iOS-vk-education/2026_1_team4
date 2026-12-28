//
//  MediaImportFile.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation

/// Файл медиа, выбранный в галерее и готовый к копированию в хранилище.
/// Источник — временный файл после выбора через PhotosPicker; хранилище
/// копирует его в директорию воспоминания и больше к источнику не обращается.
struct MediaImportFile {
    /// Временный файл-источник; должен быть доступен на момент копирования.
    var sourceURL: URL
    /// Имя файла в галерее — от него берём расширение, путь не сохраняется.
    var suggestedFilename: String
    /// Видео или фотография: определяет, в какой список попадёт запись.
    var isVideo: Bool
    /// Длительность видео в секундах; для фотографии — nil.
    var duration: TimeInterval?

    init(sourceURL: URL, suggestedFilename: String, isVideo: Bool, duration: TimeInterval? = nil) {
        self.sourceURL = sourceURL
        self.suggestedFilename = suggestedFilename
        self.isVideo = isVideo
        self.duration = duration
    }
}