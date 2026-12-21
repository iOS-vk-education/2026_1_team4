//
//  MemoryDetailViewModel.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation
import PhotosUI
import SwiftUI
import Combine
import AVFoundation
import OSLog

@MainActor
final class MemoryDetailViewModel: MemoryDetailViewModelProtocol {
    @Published private(set) var memory: Memory?
    @Published private(set) var errorMessage: String?

    // MARK: - Состояние выбора музыки

    @Published private(set) var localTracks: [Track] = []
    @Published private(set) var itunesResults: [RemoteTrack] = []
    @Published private(set) var isSearchingITunes = false
    @Published private(set) var playingPreviewURL: URL?

    private let memoryID: Memory.ID
    private let archiveService: MemoryArchiveServiceProtocol
    private let mediaLoader: MediaLoading
    private let trackLibrary: any TrackLibraryServiceProtocol
    private let network: any NetworkServiceProtocol
    private let audioDownloader: any MusicPreviewDownloading
    private let searchDebounceDuration: Duration

    /// Текущая отложенная задача поиска: новый запрос отменяет устаревшую.
    private var itunesSearchTask: Task<Void, Never>?
    private var audioPlayer: AVAudioPlayer?
    /// Потоковое превью iTunes: AVPlayer вместо AVAudioPlayer (падал на http-URL).
    private var previewPlayer: AVPlayer?

    var storageRootURL: URL { archiveService.rootURL }

    init(
        memoryID: Memory.ID,
        archiveService: MemoryArchiveServiceProtocol,
        mediaLoader: MediaLoading,
        trackLibrary: any TrackLibraryServiceProtocol,
        network: any NetworkServiceProtocol,
        audioDownloader: any MusicPreviewDownloading,
        searchDebounceDuration: Duration = .milliseconds(350)
    ) {
        self.memoryID = memoryID
        self.archiveService = archiveService
        self.mediaLoader = mediaLoader
        self.trackLibrary = trackLibrary
        self.network = network
        self.audioDownloader = audioDownloader
        self.searchDebounceDuration = searchDebounceDuration
    }

    func rename(to title: String) async {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var memory, !trimmed.isEmpty, trimmed != memory.title else { return }
        memory.title = trimmed
        do {
            try await archiveService.save(memory)
            self.memory = memory
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func load() async {
        do {
            memory = try await archiveService.memory(id: memoryID)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func handleMediaSelection(_ items: [PhotosPickerItem]) async {
        // Отмена выбора: пикер вернёт пустой список, загрузчик отдаст [] и
        // importMedia ничего не добавит — отдельная ветка не нужна.
        defer { mediaLoader.clearStagedFiles() }
        do {
            let loaded = try await mediaLoader.load(items: items)
            await importMedia(loaded)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func importMedia(_ loaded: [LoadedMediaItem]) async {
        guard let memory, !loaded.isEmpty else { return }
        let files = loaded.map {
            MediaImportFile(
                sourceURL: $0.fileURL,
                suggestedFilename: $0.suggestedFilename,
                isVideo: $0.isVideo,
                duration: $0.duration
            )
        }
        do {
            self.memory = try await archiveService.addMedia(memoryID: memory.id, files: files)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func removeMedia(_ item: MemoryMediaItem) async {
        guard let memory else { return }
        do {
            self.memory = try await archiveService.removeMedia(memoryID: memory.id, mediaIDs: [item.id])
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func movePhoto(from source: IndexSet, to destination: Int) async {
        await reorder { memory in
            memory.photos.move(fromOffsets: source, toOffset: destination)
        }
    }

    func moveVideo(from source: IndexSet, to destination: Int) async {
        await reorder { memory in
            memory.videos.move(fromOffsets: source, toOffset: destination)
        }
    }

    func dismissError() {
        errorMessage = nil
    }

    /// Меняет порядок локально и сохраняет manifest; файлы на диске не двигаются.
    private func reorder(_ mutate: (inout Memory) -> Void) async {
        guard var memory else { return }
        mutate(&memory)
        do {
            try await archiveService.save(memory)
            self.memory = memory
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Музыка

    func loadLocalTracks() async {
        do {
            localTracks = try await trackLibrary.fetch()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func importAudioFiles(urls: [URL]) async {
        do {
            _ = try await trackLibrary.importTracks(from: urls)
            await loadLocalTracks()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func fileURL(for track: Track) -> URL? {
        trackLibrary.fileURL(for: track.id)
    }

    func selectLocalTrack(_ track: Track) async {
        await saveMusic(.local(trackID: track.id))
    }

    func selectITunesTrack(_ remote: RemoteTrack) async {
        guard let memory else { return }
        errorMessage = nil
        guard let previewURL = remote.previewURL else {
            // Без превью композицию нечем заполнить в итоговом видео —
            // предлагаем локальный файл вместо тупиковой ошибки.
            errorMessage = "У композиции нет превью. Выберите локальный файл из библиотеки."
            return
        }
        // Скачанное превью — связанный файл воспоминания: папка Media/<id>/
        // удаляется сервисом вместе с воспоминанием.
        let folder = "Media/\(memory.id.uuidString)"
        let relativePath = memory.music.flatMap(Self.remoteAudioPath) == nil
            ? "\(folder)/preview.m4a"
            : "\(folder)/preview-\(UUID()).m4a"
        let destinationURL = storageRootURL.appendingPathComponent(relativePath)
        do {
            try await audioDownloader.download(from: previewURL, to: destinationURL)
        } catch {
            let cause = error as NSError
            Logger(subsystem: "Pulse", category: "Music").error(
                "Preview \(previewURL.host ?? "-", privacy: .public) \(cause.domain, privacy: .public) \(cause.code): \(cause.debugDescription, privacy: .private)"
            )
            errorMessage = "Не удалось скачать композицию. \(error.localizedDescription) Выберите локальный файл или повторите попытку."
            return
        }
        let saved = await saveMusic(.remote(
            trackID: remote.id,
            title: remote.title,
            artistName: remote.artistName,
            artworkURL: remote.artworkURL?.absoluteString,
            pageURL: remote.pageURL?.absoluteString,
            audioFileRelativePath: relativePath
        ))
        guard saved else {
            try? FileManager.default.removeItem(at: destinationURL)
            return
        }
        do {
            try await addRemoteTrackToLibrary(remote, fileURL: destinationURL)
        } catch {
            errorMessage = "Музыка сохранена в воспоминании. Не удалось обновить библиотеку. \(error.localizedDescription)"
        }
    }

    /// Добавляет композицию iTunes в библиотеку треков: она появится в списке
    /// треков и станет доступна как локальная музыка других воспоминаний.
    /// Дубликаты (название + исполнитель) пропускаем.
    private func addRemoteTrackToLibrary(_ remote: RemoteTrack, fileURL: URL) async throws {
        localTracks = try await trackLibrary.fetch()
        guard !localTracks.contains(where: { $0.title == remote.title && $0.artist == remote.artistName }) else { return }
        let track = Track(
            title: remote.title,
            artist: remote.artistName,
            duration: remote.duration,
            artworkColor: AppColors.artworkPlaceholder,
            artworkURL: remote.artworkURL
        )
        try await trackLibrary.addTrack(track, fileURL: fileURL)
        localTracks = try await trackLibrary.fetch()
    }

    func removeMusic() async {
        await saveMusic(nil)
    }

    /// Сохраняет новый источник музыки; скачанный файл прежнего remote-трека
    /// удаляется, если новый выбор его не занимает.
    @discardableResult
    private func saveMusic(_ music: MemoryMusic?) async -> Bool {
        guard var memory else { return false }
        let previousPath = memory.music.flatMap(Self.remoteAudioPath)
        let nextPath = music.flatMap(Self.remoteAudioPath)
        errorMessage = nil
        memory.music = music
        do {
            try await archiveService.save(memory)
            self.memory = memory
            if let previousPath, previousPath != nextPath {
                try? FileManager.default.removeItem(
                    at: storageRootURL.appendingPathComponent(previousPath)
                )
            }
            stopPreviewPlayback()
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    private static func remoteAudioPath(_ music: MemoryMusic?) -> String? {
        if case let .remote(_, _, _, _, _, audioFileRelativePath)? = music {
            return audioFileRelativePath
        }
        return nil
    }

    // MARK: - Поиск в iTunes

    func itunesSearchTermChanged(_ term: String) {
        itunesSearchTask?.cancel()
        let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            itunesResults = []
            isSearchingITunes = false
            return
        }
        isSearchingITunes = true
        itunesSearchTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await Task.sleep(for: self.searchDebounceDuration)
            } catch {
                return // запрос устарел, пока ждали debounce
            }
            do {
                let found = try await self.network.searchSongs(SearchQuery(term: trimmed))
                guard !Task.isCancelled else { return }
                self.itunesResults = Self.deduplicatingTracks(found)
                self.isSearchingITunes = false
            } catch is CancellationError {
                // поиск вытеснен более свежим запросом
            } catch {
                guard !Task.isCancelled else { return }
                self.itunesResults = []
                self.isSearchingITunes = false
                self.errorMessage = error.localizedDescription
            }
        }
    }

    /// iTunes отдаёт дубликаты по trackId; оставляем первое вхождение.
    private static func deduplicatingTracks(_ tracks: [RemoteTrack]) -> [RemoteTrack] {
        var seenIDs = Set<Int>()
        return tracks.filter { seenIDs.insert($0.id).inserted }
    }

    // MARK: - Прослушивание

    func togglePreviewPlayback(url: URL) {
        if playingPreviewURL == url {
            stopPreviewPlayback()
            return
        }
        stopPreviewPlayback()
        playingPreviewURL = url
        if url.isFileURL {
            // Локальный файл — AVAudioPlayer.
            guard let player = try? AVAudioPlayer(contentsOf: url) else {
                errorMessage = "Не удалось воспроизвести файл."
                playingPreviewURL = nil
                return
            }
            player.play()
            audioPlayer = player
        } else {
            // Поток превью iTunes — AVPlayer: AVAudioPlayer на http-URL
            // падает с Range out of bounds при разборе scheme.
            let player = AVPlayer(url: url)
            player.play()
            previewPlayer = player
        }
    }

    private func stopPreviewPlayback() {
        audioPlayer?.stop()
        audioPlayer = nil
        previewPlayer?.pause()
        previewPlayer = nil
        playingPreviewURL = nil
    }
}