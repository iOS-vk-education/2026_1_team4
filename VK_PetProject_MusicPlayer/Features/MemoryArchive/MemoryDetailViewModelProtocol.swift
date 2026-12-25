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

    // MARK: - Музыка

    /// Треки локальной библиотеки для выбора музыки воспоминания.
    var localTracks: [Track] { get }
    /// Результаты поиска в iTunes по последнему запросу.
    var itunesResults: [RemoteTrack] { get }
    /// Идёт поиск в iTunes; вью показывает индикатор загрузки.
    var isSearchingITunes: Bool { get }
    /// URL, который сейчас звучит (превью iTunes или локальный файл); nil — тишина.
    var playingPreviewURL: URL? { get }

    func loadLocalTracks() async
    /// Импортирует выбранные в «Файлах» аудио в библиотеку треков и перезагружает список.
    func importAudioFiles(urls: [URL]) async
    /// Путь к аудиофайлу локального трека в библиотеке; nil, если файл не найден.
    func fileURL(for track: Track) -> URL?
    func selectLocalTrack(_ track: Track) async
    /// Обновляет поисковый запрос iTunes: debounce, пустой запрос — без сети.
    func itunesSearchTermChanged(_ term: String)
    /// Скачивает превью композиции по `previewURL` и сохраняет выбор в воспоминание.
    func selectITunesTrack(_ remote: RemoteTrack) async
    func removeMusic() async
    /// Запускает или останавливает прослушивание файла по `url`.
    func togglePreviewPlayback(url: URL) async
}
