//
//  MusicPreviewDownloader.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation
import AVFoundation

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
            return message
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
        defer { try? FileManager.default.removeItem(at: temporaryURL) }
        guard let http = response as? HTTPURLResponse else {
            throw MusicPreviewError.downloadFailed("неожиданный ответ сервера")
        }
        guard (200...299).contains(http.statusCode) else {
            throw MusicPreviewError.downloadFailed("Сервер вернул HTTP \(http.statusCode).")
        }
        try FileManager.default.createDirectory(
            at: destinationURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let staged = destinationURL.deletingLastPathComponent().appendingPathComponent("\(UUID()).m4a")
        try FileManager.default.moveItem(at: temporaryURL, to: staged)
        defer { try? FileManager.default.removeItem(at: staged) }
        let asset = AVURLAsset(url: staged)
        guard try await !asset.loadTracks(withMediaType: .audio).isEmpty else {
            throw MusicPreviewError.downloadFailed("В превью нет звуковой дорожки.")
        }
        if FileManager.default.fileExists(atPath: destinationURL.path) {
            _ = try FileManager.default.replaceItemAt(destinationURL, withItemAt: staged)
        } else {
            try FileManager.default.moveItem(at: staged, to: destinationURL)
        }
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
        try FileManager.default.createDirectory(at: destinationURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("fake preview audio".utf8).write(to: destinationURL)
    }
}