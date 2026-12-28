//
//  Memory.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation

/// Тип результата воспоминания: фотооткрытка или видео.
nonisolated enum MemoryKind: String, Codable, Hashable, Sendable {
    case postcard
    case video
}

/// Фотография или видеозапись в архиве воспоминаний.
/// Бинарные данные в модель не попадают: файл лежит в хранилище,
/// а модель хранит только относительный путь к нему.
nonisolated struct MemoryMediaItem: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    /// Относительный путь к файлу в структуре хранилища PulseMemories.
    var relativePath: String
    /// Длительность видео в секундах; для фотографии — nil.
    var duration: TimeInterval?
    var photoDuration: Double?
    var trimStart: TimeInterval?
    var trimEnd: TimeInterval?

    func playbackRange(duration: TimeInterval) -> Range<TimeInterval>? {
        let start = trimStart ?? 0
        let end = min(trimEnd ?? duration, duration)
        guard duration.isFinite, start.isFinite, end.isFinite, start >= 0, end > start else { return nil }
        return start..<end
    }
    /// Размер файла в байтах; nil, если не удалось получить при импорте.
    var byteSize: Int64?

    init(id: UUID = UUID(), relativePath: String, duration: TimeInterval? = nil, byteSize: Int64? = nil) {
        self.id = id
        self.relativePath = relativePath
        self.duration = duration
        self.byteSize = byteSize
    }
}

/// Текстовый слой воспоминания.
/// Задел под будущее расширение: оформление и позиция слоя
/// появятся вместе с редактором воспоминаний.
nonisolated struct MemoryTextLayer: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var text: String
    /// Начало показа на временной шкале видео в секундах; nil — слой виден всегда.
    var startTime: TimeInterval?
    /// Окончание показа в секундах; nil — до конца шкалы.
    var endTime: TimeInterval?

    init(id: UUID = UUID(), text: String, startTime: TimeInterval? = nil, endTime: TimeInterval? = nil) {
        self.id = id
        self.text = text
        self.startTime = startTime
        self.endTime = endTime
    }
}

/// Источник музыки воспоминания.
nonisolated enum MemoryMusic: Codable, Hashable, Sendable {
    /// Локальная композиция из существующей библиотеки (TrackLibrary).
    /// Хранится устойчивая ссылка — идентификатор трека, а не копия аудиофайла.
    case local(trackID: UUID)

    /// Композиция из iTunes: метаданные и идентификатор для атрибуции.
    /// Аудиофайл скачивается по `previewURL` (задача импорта музыки) и хранится
    /// в хранилище воспоминаний; `audioFileRelativePath` — путь к нему,
    /// nil пока композиция не скачана.
    case remote(
        trackID: Int,
        title: String,
        artistName: String,
        artworkURL: String?,
        pageURL: String?,
        audioFileRelativePath: String?
    )
}

/// Доменная модель воспоминания — основы новой функциональности Pulse.
/// Модель не содержит тяжёлых бинарных данных: медиа и результат экспорта
/// хранятся файлами в архиве воспоминаний и подключаются относительными путями.
nonisolated struct Memory: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    /// Название воспоминания.
    var title: String
    /// Описание.
    var details: String
    /// Дата и время создания воспоминания в приложении.
    var createdAt: Date
    /// Дата события, если пользователь её указал.
    var eventDate: Date?
    /// Фотографии воспоминания.
    var photos: [MemoryMediaItem]
    /// Видеозаписи воспоминания.
    var videos: [MemoryMediaItem]
    /// Старые манифесты содержат только отдельные массивы фото и видео.
    var mediaOrder: [UUID]?

    var timeline: [MemoryMediaItem] {
        let all = photos + videos
        guard let mediaOrder else { return all }
        var items = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let ordered = mediaOrder.compactMap { items.removeValue(forKey: $0) }
        return ordered + all.filter { items[$0.id] != nil }
    }

    mutating func setTimeline(_ items: [MemoryMediaItem]) {
        let clips = Set(videos.map(\.id))
        mediaOrder = items.map(\.id)
        photos = items.filter { !clips.contains($0.id) }
        videos = items.filter { clips.contains($0.id) }
    }
    /// Выбранная музыка: локальная композиция или метаданные iTunes.
    var music: MemoryMusic?
    var musicClips: [MusicClip]?
    /// Тип результата: фотооткрытка или видео.
    var kind: MemoryKind
    /// Идентификатор выбранного шаблона, если шаблон выбран.
    var templateID: String?
    /// Относительный путь к готовому экспортированному файлу, если он создан.
    var exportedFile: String?
    var postcardSettings: PostcardSettings?
    /// Текстовые слои — задел под будущие надписи на открытке и таймлайн видео.
    var textLayers: [MemoryTextLayer]

    init(
        id: UUID = UUID(),
        title: String,
        details: String = "",
        createdAt: Date = .now,
        eventDate: Date? = nil,
        photos: [MemoryMediaItem] = [],
        videos: [MemoryMediaItem] = [],
        music: MemoryMusic? = nil,
        kind: MemoryKind,
        templateID: String? = nil,
        exportedFile: String? = nil,
        textLayers: [MemoryTextLayer] = []
    ) {
        self.id = id
        self.title = title
        self.details = details
        self.createdAt = createdAt
        self.eventDate = eventDate
        self.photos = photos
        self.videos = videos
        self.music = music
        self.kind = kind
        self.templateID = templateID
        self.exportedFile = exportedFile
        self.textLayers = textLayers
    }
}

nonisolated struct PostcardSettings: Codable, Hashable, Sendable {
    let aspectRatio: PostcardAspectRatio
    let font: PostcardFontChoice
    let placement: PostcardTextPlacement
    let color: PostcardInk?
    let photoID: UUID?
    var texture: PostcardTexture?
    var layout: PostcardLayout?
    var photoLayouts: [UUID: PostcardLayout]?
}

/// Поля открытки, которые редактор сохраняет в уже существующей записи.
/// Медиа, музыка, видео и порядок кадров при таком обновлении не затрагиваются.
nonisolated struct PostcardUpdate: Equatable, Sendable {
    var templateID: String?
    var title: String
    var details: String
    var eventDate: Date?
    var exportedFile: String
    var postcardSettings: PostcardSettings?
}

/// Итог атомарного обновления полей открытки в архиве.
nonisolated struct PostcardUpdateResult: Equatable, Sendable {
    let memory: Memory
    /// Относительный путь прежнего экспорта, который заменила новая запись.
    let replacedExport: String?
}

extension Memory {
    nonisolated enum GenerationState: Hashable, Sendable {
        case draft, ready
    }

    nonisolated var generationState: GenerationState {
        guard let exportedFile, !exportedFile.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .draft
        }
        return .ready
    }

    nonisolated func shareURL(in root: URL) -> URL? {
        guard generationState == .ready, let exportedFile else { return nil }
        let url = root.appendingPathComponent(exportedFile).resolvingSymlinksInPath()
        guard url.path.hasPrefix(root.resolvingSymlinksInPath().path + "/"),
              (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { return nil }
        return url
    }
}
