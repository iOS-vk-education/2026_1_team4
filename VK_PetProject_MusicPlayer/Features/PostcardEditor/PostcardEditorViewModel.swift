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
    @Published private(set) var fallbackLayout = PostcardLayout()
    @Published private(set) var photoLayouts: [UUID: PostcardLayout] = [:]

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

    var layout: PostcardLayout { layout(for: photoItem?.id) }

    func layout(for id: UUID?) -> PostcardLayout {
        guard let id else { return fallbackLayout }
        if memory?.videos.contains(where: { $0.id == id }) == true { return .init() }
        return photoLayouts[id] ?? fallbackLayout
    }

    var renderState: PostcardRenderState {
        makeRenderState(photo: photoImage, layout: layout)
    }

    /// Состояние холста с переданным кадром. Экспорт видео рисует сцены
    /// с собственными фотографиями, не меняя выбранное фото в редакторе.
    private func makeRenderState(photo: UIImage?, layout: PostcardLayout) -> PostcardRenderState {
        PostcardRenderState(
            template: template,
            aspectRatio: aspectRatio,
            photo: photo,
            title: title,
            caption: caption,
            dateText: Self.dateFormatter.string(from: eventDate ?? Date()),
            musicLine: musicLine,
            fontChoice: fontChoice,
            textColor: textColor,
            placement: placement,
            layout: layout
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
            let settings = memory.postcardSettings
            fallbackLayout = settings?.layout ?? .init()
            photoLayouts = settings?.photoLayouts ?? [:]
            if let texture = settings?.texture { template.texture = texture }
            aspectRatio = settings?.aspectRatio ?? .square
            fontChoice = settings?.font ?? template.defaultFont
            textColor = settings?.color?.color ?? template.defaultTextColor
            placement = settings?.placement ?? template.defaultPlacement
            title = memory.title
            caption = memory.details
            eventDate = memory.eventDate
            if let item = memory.photos.first(where: { $0.id == settings?.photoID }) ?? memory.photos.first {
                await selectPhoto(item)
            }
            musicLine = await resolveMusicLine(memory.music)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Обновляем вложения, сохраняя несохранённый текст и оформление.
    func updateMedia(_ updated: Memory) async {
        memory = updated
        let photoIDs = Set(updated.photos.map(\.id))
        photoLayouts = photoLayouts.filter { photoIDs.contains($0.key) }
        if let selected = updated.photos.first(where: { $0.id == photoItem?.id }) {
            photoItem = selected
        } else {
            await selectPhoto(updated.photos.first)
        }
        localTracks = []
        musicLine = await resolveMusicLine(updated.music)
    }

    @Published private(set) var orderSave: Task<Void, Never>?

    func commitLayouts(_ layouts: [UUID: PostcardLayout], fallback: PostcardLayout) async {
        let photoIDs = Set(memory?.photos.map(\.id) ?? [])
        fallbackLayout = fallback
        photoLayouts = layouts.filter { photoIDs.contains($0.key) && $0.value != fallback }
        await saveDraft()
    }

    func saveDraft() async {
        await orderSave?.value
        guard var updated = memory else { return }
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { updated.title = name }
        updated.details = caption
        updated.eventDate = eventDate
        updated.templateID = template.id
        updated.postcardSettings = settings(photoID: photoItem?.id)
        if updated != memory { await persist(updated) }
    }

    func moveMedia(from source: IndexSet, to destination: Int) {
        guard orderSave == nil, let original = memory else { return }
        var items = original.timeline
        guard !source.isEmpty, source.allSatisfy(items.indices.contains),
              (0...items.count).contains(destination) else { return }
        items.move(fromOffsets: source, toOffset: destination)
        guard items != original.timeline else { return }
        var updated = original
        updated.setTimeline(items)

        // Фиксируем кадры до сброса жеста, не дожидаясь записи манифеста.
        memory = updated
        orderSave = Task {
            defer { orderSave = nil }
            do {
                try await archiveService.save(updated)
            } catch {
                memory = original
                errorMessage = error.localizedDescription
            }
        }
    }

    func setPhotoDuration(_ seconds: Double, id: UUID, all: Bool) async {
        guard var updated = memory, (0.5...30).contains(seconds) else { return }
        for i in updated.photos.indices where all || updated.photos[i].id == id {
            updated.photos[i].photoDuration = seconds
        }
        await persist(updated)
        photoItem = memory?.photos.first { $0.id == photoItem?.id }
    }

    func trimVideo(id: UUID, start: Double, end: Double, duration: Double) async {
        guard var updated = memory, let index = updated.videos.firstIndex(where: { $0.id == id }),
              duration.isFinite, start >= 0, end <= duration, start < end else { return }
        updated.videos[index].duration = duration
        updated.videos[index].trimStart = start
        updated.videos[index].trimEnd = end
        await persist(updated)
    }

    private func persist(_ updated: Memory) async {
        do {
            try await archiveService.save(updated)
            memory = updated
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Пресеты

    enum SamplePhoto: String {
        case coast = "PresetCoast"
        case lake = "PresetLake"
    }

    @Published var samplePhoto: SamplePhoto = .coast {
        didSet { photoImage = UIImage(named: samplePhoto.rawValue) }
    }

    convenience init(preset: PostcardPreset, tracks: any TrackLibraryServiceProtocol) {
        // Изолированный предпросмотр: нет записи в пользовательском архиве.
        self.init(memoryID: UUID(), archiveService: MemoryArchiveServiceMock(), trackLibrary: tracks,
                  rendering: ImageRendererPostcardRendering())
        loadStyle(preset)
        title = "Летнее путешествие"
        caption = "День, который хочется запомнить"
        photoImage = UIImage(named: samplePhoto.rawValue)
    }

    func loadStyle(_ preset: PostcardPreset) {
        fallbackLayout = preset.layout ?? .init()
        photoLayouts = [:]
        template = PostcardTemplates.template(id: preset.templateID)
        template.texture = preset.texture
        aspectRatio = preset.aspectRatio
        fontChoice = preset.fontChoice
        placement = preset.textPlacement
        textColor = preset.ink?.color ?? template.defaultTextColor
    }

    func makePreset(name: String) async throws -> PostcardPreset {
        var trackID: UUID?
        switch memory?.music {
        case .local(let id):
            trackID = id
        case .remote(_, let title, let artist, _, _, _):
            let tracks = try await trackLibrary.fetch()
            trackID = tracks.first { $0.title == title && $0.artist == artist }?.id
        case nil:
            break
        }
        return PostcardPreset(
            name: name, templateID: template.id, aspectRatio: aspectRatio,
            fontChoice: fontChoice, textPlacement: placement, texture: template.texture,
            ink: PostcardInk.allCases.first { $0.color == textColor }, musicTrackID: trackID,
            layout: layout == .init() ? nil : layout
        )
    }

    func applyPreset(_ preset: PostcardPreset) async throws -> String? {
        guard var updated = memory else { throw CocoaError(.fileReadNoSuchFile) }
        var notice: String?
        updated.musicClips = nil
        if let id = preset.musicTrackID {
            localTracks = try await trackLibrary.fetch()
            if localTracks.contains(where: { $0.id == id }),
               let url = trackLibrary.fileURL(for: id), FileManager.default.isReadableFile(atPath: url.path) {
                updated.music = .local(trackID: id)
            } else {
                updated.music = nil
                notice = String(localized: "Оформление применено без музыки. Трек больше не доступен.")
            }
        } else {
            updated.music = nil
        }
        updated.templateID = PostcardTemplates.template(id: preset.templateID).id
        updated.postcardSettings = PostcardSettings(
            aspectRatio: preset.aspectRatio, font: preset.fontChoice, placement: preset.textPlacement,
            color: preset.ink, photoID: photoItem?.id, texture: preset.texture, layout: preset.layout
        )
        try await archiveService.save(updated)
        memory = updated
        loadStyle(preset)
        musicLine = await resolveMusicLine(updated.music)
        return notice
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
        fallbackLayout = .init()
        photoLayouts = [:]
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
        photoImage = item.flatMap { loadPhotoImage(for: $0) }
    }

    /// Уменьшенная копия фотографии из архива для предпросмотра или кадра видео.
    func loadPhotoImage(for item: MemoryMediaItem) -> UIImage? {
        let fileURL = archiveService.rootURL.appendingPathComponent(item.relativePath)
        return Self.downsampledImage(at: fileURL)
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
        guard let memory else {
            errorMessage = "Воспоминание не загружено."
            return
        }
        guard !isExporting, !isGeneratingVideo else { return }
        errorMessage = nil
        isExporting = true
        defer { isExporting = false }

        do {
            let data = try rendering.render(state: renderState)

            let stamp = UUID().uuidString
            let relativePath = "Export/\(memory.id.uuidString)/postcard-\(stamp).png"
            let destination = archiveService.rootURL.appendingPathComponent(relativePath)
            try FileManager.default.createDirectory(
                at: destination.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try data.write(to: destination, options: .atomic)
            try await saveExport(memoryID: memory.id, path: relativePath, photoID: photoItem?.id)
            exportedFileRelativePath = relativePath
            generatedVideoFileURL = nil
            generatedVideoRelativePath = nil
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
        guard !isGeneratingVideo, !isExporting else { return }
        let selectedPhoto = photoItem
        errorMessage = nil
        generatedVideoRelativePath = nil
        generatedVideoFileURL = nil
        isGeneratingVideo = true
        defer { isGeneratingVideo = false }

        do {
            var soundtrack: [ResolvedMusic] = []
            for clip in memory.clips {
                guard let url = await resolveMusicFileURL(clip.music) else {
                    throw VideoComposerError.exportFailed("выберите музыку заново — файл не найден")
                }
                soundtrack.append(ResolvedMusic(clip: clip, url: url))
            }
            let items: [MemoryMediaItem?] = memory.timeline.isEmpty ? [nil] : memory.timeline
            let videoIDs = Set(memory.videos.map(\.id))
            var scenes: [VideoScene] = []
            for item in items {
                let frameLayout = layout(for: item?.id)
                var clip: VideoScene.Clip?
                let framePhoto: UIImage?
                if let item, videoIDs.contains(item.id) {
                    let placeholder = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).image { context in
                        UIColor.black.setFill()
                        context.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
                    }
                    framePhoto = placeholder
                    clip = VideoScene.Clip(url: photoFileURL(item), item: item,
                                           frame: PostcardCanvas.clipFrame(for: makeRenderState(photo: placeholder, layout: frameLayout)),
                                           rotation: template.photoRotationDegrees)
                } else {
                    framePhoto = item.flatMap { loadPhotoImage(for: $0) }
                }
                let data = try rendering.render(state: makeRenderState(photo: framePhoto, layout: frameLayout))
                guard let image = UIImage(data: data) else { throw PostcardExportError.renderingFailed }
                var scene = VideoScene(background: image, clip: clip)
                scene.photoDuration = item?.photoDuration ?? 3
                scenes.append(scene)
            }

            let stamp = UUID().uuidString
            let relativePath = "Export/\(memory.id.uuidString)/postcard-\(stamp).mp4"
            let outputURL = archiveService.rootURL.appendingPathComponent(relativePath)
            try FileManager.default.createDirectory(
                at: outputURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            var completed = false
            defer { if !completed { try? FileManager.default.removeItem(at: outputURL) } }
            try await videoComposer.composeTimeline(scenes, soundtrack: soundtrack, output: outputURL)

            try await saveExport(memoryID: memory.id, path: relativePath, photoID: selectedPhoto?.id)
            completed = true
            exportedFileRelativePath = nil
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
    func resolveMusicFileURL(_ music: MemoryMusic?) async -> URL? {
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

    func resolveMusicLine(_ music: MemoryMusic?) async -> String? {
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

    private func settings(photoID: UUID?) -> PostcardSettings {
        PostcardSettings(
            aspectRatio: aspectRatio,
            font: fontChoice,
            placement: placement,
            color: PostcardInk.allCases.first { $0.color == textColor },
            photoID: photoID,
            texture: template.texture,
            layout: fallbackLayout == .init() ? nil : fallbackLayout,
            photoLayouts: photoLayouts.isEmpty ? nil : photoLayouts
        )
    }

    /// Сохраняет поля открытки в актуальной записи архива: фото, видео и музыка,
    /// появившиеся после открытия редактора, не перезаписываются старой копией.
    private func saveExport(memoryID: Memory.ID, path: String, photoID: UUID?) async throws {
        let update = PostcardUpdate(
            templateID: template.id,
            title: title,
            details: caption,
            eventDate: eventDate,
            exportedFile: path,
            postcardSettings: settings(photoID: photoID)
        )
        do {
            let result = try await archiveService.updatePostcard(id: memoryID, with: update)
            memory = result.memory
            // Удаляем предыдущий результат только после успешной записи манифеста.
            if let previous = result.replacedExport, previous != path {
                removeExportFile(at: previous)
            }
        } catch {
            try? FileManager.default.removeItem(at: archiveService.rootURL.appendingPathComponent(path))
            throw error
        }
    }

    /// Удаляет прежний экспорт, только если путь ведёт к обычному файлу внутри хранилища.
    private func removeExportFile(at relativePath: String) {
        let root = archiveService.rootURL.resolvingSymlinksInPath()
        let url = root.appendingPathComponent(relativePath).resolvingSymlinksInPath()
        guard url.path.hasPrefix(root.path + "/"),
              (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else {
            return
        }
        try? FileManager.default.removeItem(at: url)
    }
}
