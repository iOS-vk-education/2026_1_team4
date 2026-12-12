//
//  PostcardEditorViewModel.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import SwiftUI
import ImageIO
import Combine

/// Редактор фотооткрытки: собирает состояние холста из воспоминания,
/// показывает предпросмотр и экспортирует PNG через `PostcardRendering`.
@MainActor
final class PostcardEditorViewModel: PostcardEditorViewModelProtocol {
    // MARK: - Dependencies

    private let memoryID: Memory.ID
    private let archiveService: MemoryArchiveServiceProtocol
    private let trackLibrary: any TrackLibraryServiceProtocol
    private let rendering: PostcardRendering
    private let videoComposer: VideoComposer

    // MARK: - Published state

    @Published private(set) var memory: Memory?
    @Published private(set) var errorMessage: String?

    @Published var template: PostcardTemplate
    @Published var aspectRatio: PostcardAspectRatio = .square
    @Published private(set) var photoItem: MemoryMediaItem?
    @Published private(set) var photoImage: UIImage?
    @Published var fontChoice: PostcardFontChoice
    @Published var textColor: Color
    @Published var placement: PostcardTextPlacement

    @Published var title: String = ""
    @Published var caption: String = ""
    @Published var eventDate: Date?

    @Published private(set) var isExporting = false
    @Published private(set) var exportedFileRelativePath: String?
    @Published private(set) var musicLine: String?

    @Published private(set) var isGeneratingVideo = false
    @Published private(set) var generatedVideoRelativePath: String?
    @Published private(set) var generatedVideoFileURL: URL?

    /// Все треки библиотеки — для разрешения локального трека воспоминания.
    private var localTracks: [Track] = []

    // MARK: - Derived

    var canvasSize: CGSize {
        PostcardCanvas.canvasSize(aspectRatio: aspectRatio)
    }

    var renderState: PostcardRenderState {
        PostcardRenderState(
            template: template,
            aspectRatio: aspectRatio,
            photo: photoImage,
            title: title,
            caption: caption,
            dateText: Self.dateFormatter.string(from: eventDate ?? Date()),
            musicLine: musicLine,
            fontChoice: fontChoice,
            textColor: textColor,
            placement: placement
        )
    }

    // MARK: - Init

    init(
        memoryID: Memory.ID,
        archiveService: MemoryArchiveServiceProtocol,
        trackLibrary: any TrackLibraryServiceProtocol,
        rendering: PostcardRendering,
        videoComposer: VideoComposer = AVFoundationVideoComposer()
    ) {
        self.memoryID = memoryID
        self.archiveService = archiveService
        self.trackLibrary = trackLibrary
        self.rendering = rendering
        self.videoComposer = videoComposer

        let defaultTemplate = PostcardTemplates.polaroid
        self.template = defaultTemplate
        fontChoice = defaultTemplate.defaultFont
        textColor = defaultTemplate.defaultTextColor
        placement = defaultTemplate.defaultPlacement
    }

    // MARK: - Loading

    func load() async {
        do {
            guard let memory = try await archiveService.memory(id: memoryID) else {
                errorMessage = "Воспоминание не найдено."
                return
            }
            self.memory = memory
            template = PostcardTemplates.template(id: memory.templateID)
            fontChoice = template.defaultFont
            textColor = template.defaultTextColor
            placement = template.defaultPlacement
            title = memory.title
            caption = memory.details
            eventDate = memory.eventDate
            if let item = memory.photos.first {
                await selectPhoto(item)
            }
            musicLine = await resolveMusicLine(memory.music)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Editing

    func titleChanged(_ text: String) {
        title = text
    }

    func captionChanged(_ text: String) {
        caption = text
    }

    func eventDateChanged(_ date: Date?) {
        eventDate = date
    }

    func selectTemplate(_ template: PostcardTemplate) {
        self.template = template
        // Новый стиль заметно отличается: применяем его типографику по умолчанию.
        fontChoice = template.defaultFont
        textColor = template.defaultTextColor
        placement = template.defaultPlacement
    }

    func selectAspectRatio(_ ratio: PostcardAspectRatio) {
        aspectRatio = ratio
    }

    func selectPhoto(_ item: MemoryMediaItem?) async {
        photoItem = item
        guard let item else {
            photoImage = nil
            return
        }
        let fileURL = archiveService.rootURL.appendingPathComponent(item.relativePath)
        photoImage = Self.downsampledImage(at: fileURL)
    }

    func photoFileURL(_ item: MemoryMediaItem) -> URL {
        // Относительный путь хранится в манифесте; корень — в хранилище приложения.
        archiveService.rootURL.appendingPathComponent(item.relativePath)
    }

    func selectFont(_ choice: PostcardFontChoice) {
        fontChoice = choice
    }

    func selectTextColor(_ color: Color) {
        textColor = color
    }

    func selectPlacement(_ placement: PostcardTextPlacement) {
        self.placement = placement
    }

    func dismissError() {
        errorMessage = nil
    }

    // MARK: - Export

    /// Рендерит открытку и сохраняет PNG в директорию воспоминания.
    /// Предыдущий экспорт удаляется только после успешной записи нового файла.
    func exportPostcard() async {
        guard var memory else {
            errorMessage = "Воспоминание не загружено."
            return
        }
        isExporting = true
        defer { isExporting = false }

        do {
            let data = try rendering.render(state: renderState)

            let stamp = Self.timestampFormatter.string(from: Date())
            let relativePath = "Export/\(memory.id.uuidString)/postcard-\(stamp).png"
            let destination = archiveService.rootURL.appendingPathComponent(relativePath)
            try FileManager.default.createDirectory(
                at: destination.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try data.write(to: destination)

            let previousExport = memory.exportedFile
            memory.templateID = template.id
            memory.title = title
            memory.details = caption
            memory.eventDate = eventDate
            memory.exportedFile = relativePath
            try await archiveService.save(memory)

            self.memory = memory
            exportedFileRelativePath = relativePath

            if let previousExport, previousExport != relativePath {
                let previousURL = archiveService.rootURL.appendingPathComponent(previousExport)
                try? FileManager.default.removeItem(at: previousURL)
            }
        } catch let error as PostcardExportError {
            errorMessage = error.errorDescription
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Видео

    /// Собирает видео-открытку: по одному кадру-сцене на каждое фото
    /// (или одна текстовая карточка, если фото нет), музыка из воспоминания.
    func generateVideo() async {
        guard let memory else {
            errorMessage = "Воспоминание не загружено."
            return
        }
        guard !isGeneratingVideo else { return }
        errorMessage = nil
        generatedVideoRelativePath = nil
        generatedVideoFileURL = nil
        isGeneratingVideo = true
        defer { isGeneratingVideo = false }

        do {
            let musicFileURL = await resolveMusicFileURL(memory.music)
            if memory.music != nil && musicFileURL == nil {
                throw VideoComposerError.exportFailed("выберите музыку заново — файл не найден")
            }
            let photoItems: [MemoryMediaItem?] = memory.photos.isEmpty ? [nil] : memory.photos
            var scenes: [UIImage] = []
            for item in photoItems {
                await selectPhoto(item)
                let data = try rendering.render(state: renderState)
                guard let image = UIImage(data: data) else {
                    throw PostcardExportError.renderingFailed
                }
                scenes.append(image)
            }

            let stamp = Self.timestampFormatter.string(from: Date())
            let relativePath = "Export/\(memory.id.uuidString)/postcard-\(stamp).mp4"
            let outputURL = archiveService.rootURL.appendingPathComponent(relativePath)
            try FileManager.default.createDirectory(
                at: outputURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try await videoComposer.composeVideo(
                sceneImages: scenes,
                musicFileURL: musicFileURL,
                outputURL: outputURL,
                secondsPerScene: 3
            )

            generatedVideoRelativePath = relativePath
            generatedVideoFileURL = outputURL
        } catch let error as VideoComposerError {
            errorMessage = error.errorDescription
        } catch let error as PostcardExportError {
            errorMessage = error.errorDescription
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Helpers

    /// Полный URL аудиофайла воспоминания: для iTunes — скачанный файл в хранилище,
    /// для локального трека — файл библиотеки треков.
    private func resolveMusicFileURL(_ music: MemoryMusic?) async -> URL? {
        switch music {
        case .remote(_, _, _, _, _, let audioFileRelativePath):
            guard let audioFileRelativePath else { return nil }
            return archiveService.rootURL.appendingPathComponent(audioFileRelativePath)
        case .local(let trackID):
            if trackLibrary.fileURL(for: trackID) == nil {
                localTracks = (try? await trackLibrary.fetch()) ?? []
            }
            return trackLibrary.fileURL(for: trackID)
        case nil:
            return nil
        }
    }

    private func resolveMusicLine(_ music: MemoryMusic?) async -> String? {
        switch music {
        case .remote(let trackID, let trackTitle, let artistName, _, _, _):
            let title = trackTitle.isEmpty ? "Композиция \(trackID)" : trackTitle
            return artistName.isEmpty ? title : "\(title) — \(artistName)"
        case .local(let trackID):
            if localTracks.isEmpty {
                localTracks = (try? await trackLibrary.fetch()) ?? []
            }
            guard let track = localTracks.first(where: { $0.id == trackID }) else { return nil }
            return track.artist.isEmpty ? track.title : "\(track.title) — \(track.artist)"
        case nil:
            return nil
        }
    }

    /// Даунсэмпл фотографии через ImageIO: холст рисуется в 1080px,
    /// в память грузить полный оригинал незачем.
    private static func downsampledImage(at url: URL, maxPixelSize: Int = 1400) -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false as CFBoolean] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions) else {
            return UIImage(contentsOfFile: url.path)
        }
        let thumbnailOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "d MMMM yyyy"
        return formatter
    }()

    private static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter
    }()
}