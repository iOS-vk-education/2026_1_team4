//
//  MusicPreviewDownloader.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation

/// Скачивание аудио-превью композиции в хранилище воспоминаний.
/// Отдельный протокол, чтобы выбор музыки в MemoryDetailViewModel
/// не зависел от URLSession напрямую.
protocol MusicPreviewDownloading: Sendable {
    /// Скачивает файл по `sourceURL` и перекладывает его в `destinationURL`,
    /// создавая родительские папки; существующий файл замещает.
    func download(from sourceURL: URL, to destinationURL: URL) async throws
}

/// Ошибки скачивания превью.
enum MusicPreviewError: LocalizedError, Equatable {
    case downloadFailed(String)

    var errorDescription: String? {
        switch self {
        case .downloadFailed(let message):
            return "Не удалось скачать композицию: \(message)"
        }
    }
}

/// Реализация поверх URLSession: download в tmp, затем move в хранилище.
struct URLSessionMusicPreviewDownloader: MusicPreviewDownloading {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func download(from sourceURL: URL, to destinationURL: URL) async throws {
        let (temporaryURL, response) = try await session.download(from: sourceURL)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw MusicPreviewError.downloadFailed("неожиданный ответ сервера")
        }
        try FileManager.default.createDirectory(
            at: destinationURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        if FileManager.default.fileExists(atPath: destinationURL.path) {
            try FileManager.default.removeItem(at: destinationURL)
        }
        try FileManager.default.moveItem(at: temporaryURL, to: destinationURL)
    }
}

/// Мок для тестов и превью: пишет фиктивные байты, умеет ошибаться и задерживаться.
@MainActor
final class MusicPreviewDownloaderMock: MusicPreviewDownloading {
    var error: MusicPreviewError?
    var delay: Duration = .zero

    private(set) var downloadCallCount = 0
    private(set) var lastSourceURL: URL?
    private(set) var lastDestinationURL: URL?

    func download(from sourceURL: URL, to destinationURL: URL) async throws {
        downloadCallCount += 1
        lastSourceURL = sourceURL
        lastDestinationURL = destinationURL
        if delay != .zero {
            try await Task.sleep(for: delay)
        }
        if let error {
            throw error
        }
        try Data("fake preview audio".utf8).write(to: destinationURL)
    }
}