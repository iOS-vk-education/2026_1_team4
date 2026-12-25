//
//  ArtworkDownloader.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 25.12.2026.
//

import Foundation

/// Загрузка обложки трека во время добавления в локальную библиотеку.
/// Отдельный протокол, чтобы сервис библиотеки не зависел от URLSession напрямую.
protocol ArtworkDownloading: Sendable {
    /// Возвращает данные изображения обложки по удалённому URL.
    func download(from sourceURL: URL) async throws -> Data
}

/// Ошибки загрузки обложки. Сбой загрузки не отменяет добавление трека:
/// библиотека просто сохранит его с плейсхолдером вместо обложки.
enum ArtworkDownloadError: LocalizedError, Equatable {
    case invalidResponse
    case httpStatus(Int)
    case emptyData

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Неожиданный ответ сервера при загрузке обложки."
        case .httpStatus(let code):
            return "Сервер вернул HTTP \(code) при загрузке обложки."
        case .emptyData:
            return "Сервер вернул пустую обложку."
        }
    }
}

/// Реализация поверх URLSession: скачивает изображение в память.
struct URLSessionArtworkDownloader: ArtworkDownloading {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func download(from sourceURL: URL) async throws -> Data {
        let (data, response) = try await session.data(from: sourceURL)
        guard let http = response as? HTTPURLResponse else {
            throw ArtworkDownloadError.invalidResponse
        }
        guard (200...299).contains(http.statusCode) else {
            throw ArtworkDownloadError.httpStatus(http.statusCode)
        }
        guard !data.isEmpty else {
            throw ArtworkDownloadError.emptyData
        }
        return data
    }
}

/// Мок для тестов и превью: отдаёт заданные данные, умеет ошибаться и запоминает запросы.
@MainActor
final class ArtworkDownloaderMock: ArtworkDownloading {
    var data: Data
    var error: Error?
    private(set) var requestedURLs: [URL] = []

    /// Валидный PNG 1×1 — чтобы проверять сохранение и декодирование обложки.
    static let samplePNG = Data(
        base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="
    )!

    init(data: Data = ArtworkDownloaderMock.samplePNG, error: Error? = nil) {
        self.data = data
        self.error = error
    }

    func download(from sourceURL: URL) async throws -> Data {
        requestedURLs.append(sourceURL)
        if let error {
            throw error
        }
        return data
    }
}
