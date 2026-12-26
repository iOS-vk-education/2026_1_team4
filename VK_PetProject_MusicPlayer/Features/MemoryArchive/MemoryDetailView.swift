import SwiftUI
import PhotosUI
import AVKit

struct MemoryDetailView: View {
    @StateObject private var media: MemoryDetailViewModel
    @StateObject private var editor: PostcardEditorViewModel
    @State private var presets = PresetListModel()
    @State private var selection: [PhotosPickerItem] = []
    @State private var choosingMusic = false
    @State private var replacing: MusicClip?
    @State private var editingClip: MusicClip?
    @State private var timingPhoto: MemoryMediaItem?
    @State private var trimming: MemoryMediaItem?
    @State private var result: ExportResult?
    @State private var working = false

    init(
        memoryID: Memory.ID,
        archiveService: MemoryArchiveServiceProtocol,
        mediaLoader: MediaLoading,
        trackLibrary: any TrackLibraryServiceProtocol,
        network: any NetworkServiceProtocol,
        audioDownloader: any MusicPreviewDownloading,
        postcardRendering: PostcardRendering = ImageRendererPostcardRendering()
    ) {
        _media = StateObject(wrappedValue: MemoryDetailViewModel(
            memoryID: memoryID, archiveService: archiveService, mediaLoader: mediaLoader,
            trackLibrary: trackLibrary, network: network, audioDownloader: audioDownloader
        ))
        _editor = StateObject(wrappedValue: PostcardEditorViewModel(
            memoryID: memoryID, archiveService: archiveService, trackLibrary: trackLibrary,
            rendering: postcardRendering
        ))
    }

    private var busy: Bool {
        working || presets.busy || editor.isGeneratingVideo || editor.isExporting
    }

    var body: some View {
        List {
            if let memory = editor.memory {
                timeline(memory)
                music(memory)
                PostcardEditorView(viewModel: editor, presets: presets)
                if memory.photos.isEmpty == false || memory.videos.isEmpty {
                    Button("Сохранить кадр как PNG", systemImage: "photo") {
                        generate(image: true)
                    }
                }
            } else if editor.errorMessage == nil {
                ProgressView()
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) { actions }
        .disabled(busy)
        .allowsHitTesting(editor.orderSave == nil)
        .navigationTitle("Воспоминание")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(busy)
        .toolbar(.hidden, for: .tabBar)
        .task {
            guard editor.memory == nil else { return }
            await editor.load()
            await presets.refresh()
        }
        .onDisappear {
            media.stopPreviewPlayback()
            if !busy { Task { await editor.saveDraft() } }
        }
        .onChange(of: selection) { _, items in
            guard !items.isEmpty else { return }
            selection = []
            update { await media.handleMediaSelection(items) }
        }
        .sheet(isPresented: $choosingMusic, onDismiss: finishSelection) {
            MemoryMusicPickerView(viewModel: media) { choosingMusic = false }
        }
        .sheet(item: $editingClip, onDismiss: { media.discardSelection() }) { clip in
            if let memory = editor.memory {
                MusicDraftView(clip: clip, memory: memory, editor: editor) { draft, all in
                    var updated = memory
                    updated.insertClip(draft, applyToAll: all)
                    media.acceptSelection()
                    update { await media.saveClips(updated) }
                }
            }
        }
        .sheet(item: $timingPhoto) { item in
            PhotoDurationView(seconds: item.photoDuration ?? 3) { seconds, all in
                run { await editor.setPhotoDuration(seconds, id: item.id, all: all) }
            }
        }
        .sheet(item: $trimming) { item in
            ClipTrimView(item: item, url: editor.photoFileURL(item)) { start, end, duration in
                run { await editor.trimVideo(id: item.id, start: start, end: end, duration: duration) }
            }
        }
        .sheet(item: $result) { file in
            ExportPreview(url: file.url)
        }
        .alert("Не удалось выполнить действие", isPresented: Binding(
            get: { !choosingMusic && (editor.errorMessage ?? media.errorMessage) != nil },
            set: { if !$0 { editor.dismissError(); media.dismissError() } }
        )) {
            Button("Закрыть", role: .cancel) {}
        } message: {
            Text(editor.errorMessage ?? media.errorMessage ?? "")
        }
    }

    private func timeline(_ memory: Memory) -> some View {
        Section {
            if !memory.timeline.isEmpty {
                MediaTimeline(memory: memory, editor: editor, timing: { timingPhoto = $0 }, trim: { trimming = $0 }, remove: { item in
                    update { await media.removeMedia(item) }
                }, move: { offsets, destination in
                    editor.moveMedia(from: offsets, to: destination)
                })
            }
            PhotosPicker(selection: $selection, maxSelectionCount: 30, selectionBehavior: .ordered,
                         matching: .any(of: [.images, .videos])) {
                Label("Добавить фото и видео", systemImage: "plus.circle")
            }
        } header: {
            Text("Фото и видео")
        } footer: {
            if !memory.timeline.isEmpty {
                Text("Меняйте порядок стрелками или перетаскиванием за ручку. Нажмите на время под фото для настройки, на фото — для выбора обложки, на видео — для обрезки.")
            }
        }
    }

    private func choose(_ memory: Memory, replacing clip: MusicClip? = nil) {
        replacing = clip
        media.beginMusicSelection(memory)
        choosingMusic = true
    }

    private func finishSelection() {
        media.stopPreviewPlayback()
        guard let music = media.stagedMusic, let memory = editor.memory else { return }
        if var clip = replacing {
            clip.music = music
            clip.offset = 0
            editingClip = clip
        } else if let first = memory.nextMusicPosition {
            let end = memory.clips.first { $0.first > first }?.first ?? memory.sceneDurations.count
            editingClip = MusicClip(music: music, first: first, last: end - 1)
        }
    }

    private func music(_ memory: Memory) -> some View {
        Section {
            ForEach(memory.clips) { clip in
                HStack {
                    Button { editingClip = clip } label: {
                        MusicSummary(clip: clip, durations: memory.sceneDurations, editor: editor)
                            .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Menu {
                        Button("Заменить трек", systemImage: "arrow.triangle.2.circlepath") { choose(memory, replacing: clip) }
                        Button("Удалить", systemImage: "trash", role: .destructive) {
                            var updated = memory
                            updated.setClips(memory.clips.filter { $0.id != clip.id })
                            update { await media.saveClips(updated) }
                        }
                    } label: { Image(systemName: "ellipsis.circle").frame(width: 44, height: 44) }
                }.buttonStyle(.borderless)
            }
            if memory.nextMusicPosition != nil {
                Button("Добавить музыку", systemImage: "plus.circle") { choose(memory) }
            }
        } header: { Text("Музыка") } footer: {
            if !memory.clips.isEmpty {
                Text("Нажмите на трек, чтобы выбрать кадры, начало музыки и переход. При перестановке кадров музыка остаётся на своих местах.")
            }
        }
    }

    private var actions: some View {
        let url = editor.memory?.shareURL(in: media.storageRootURL)
        let hasVideo = url?.pathExtension.lowercased() == "mp4"
        return VStack(spacing: 8) {
            if let memory = editor.memory {
                let durations = memory.sceneDurations
                Text(durations.contains(0) ? "Длительность видео неизвестна" : "Кадров: \(durations.count) · Длительность: \(movieTime(durations.reduce(0, +)))")
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            if let url {
                HStack(spacing: 12) {
                    Button { result = ExportResult(url: url) } label: {
                        if hasVideo {
                            Label("Посмотреть видео", systemImage: "play.fill")
                                .frame(maxWidth: .infinity)
                        } else {
                            Label("Посмотреть открытку", systemImage: "photo")
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    ShareLink(item: url)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.bordered)
                }
                .controlSize(.large)
            }
            if busy {
                ProgressView().frame(maxWidth: .infinity, minHeight: 44)
            } else if hasVideo {
                Button("Сгенерировать ещё раз", systemImage: "arrow.clockwise") {
                    generate(image: false)
                }
                .frame(minHeight: 40)
            } else {
                Button { generate(image: false) } label: {
                    Label("Сгенерировать", systemImage: "film").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(editor.memory == nil)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.regularMaterial)
    }

    private func generate(image: Bool) {
        run {
            if image { await editor.exportPostcard() } else { await editor.generateVideo() }
            if editor.errorMessage == nil, let url = editor.memory?.shareURL(in: media.storageRootURL) {
                result = ExportResult(url: url)
            }
        }
    }

    private func update(_ action: @escaping @MainActor () async -> Void) {
        guard let memory = editor.memory else { return }
        run {
            media.prepareForEditing(memory)
            await action()
            if let updated = media.memory { await editor.updateMedia(updated) }
        }
    }

    private func run(_ action: @escaping @MainActor () async -> Void) {
        guard !busy else { return }
        working = true
        Task {
            defer { working = false }
            await action()
        }
    }
}

private struct ExportResult: Identifiable {
    let url: URL
    var id: URL { url }
}

private struct ExportPreview: View {
    let url: URL
    @State private var player: AVPlayer?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack {
                if url.pathExtension.lowercased() == "mp4" {
                    VideoPlayer(player: player)
                        .onAppear {
                            player = AVPlayer(url: url)
                            player?.play()
                        }
                        .onDisappear { player?.pause() }
                } else if let image = UIImage(contentsOfFile: url.path) {
                    Image(uiImage: image).resizable().scaledToFit()
                }
                ShareLink("Поделиться", item: url).padding()
            }
            .navigationTitle("Результат")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Готово") { dismiss() } }
        }
    }
}
