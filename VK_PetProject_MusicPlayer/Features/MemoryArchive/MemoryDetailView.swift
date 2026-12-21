//
//  MemoryDetailView.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import SwiftUI
import PhotosUI

struct MemoryDetailView: View {
    private enum Constants {
        static let photosSectionTitle = "Фотографии"
        static let videosSectionTitle = "Видео"
        static let addMediaTitle = "Добавить фото или видео"
        nonisolated static let addMediaIcon = "plus"
        static let editTitle = "Изменить"
        static let editIcon = "pencil"
        static let okTitle = "OK"
        static let cancelTitle = "Отмена"
        static let noMediaTitle = "Медиа пока нет"
        static let noMediaSubtitle = "Добавьте фото или видео кнопкой +"
        static let noMediaIcon = "photo.on.rectangle.angled"
        static let musicSectionTitle = "Музыка"
        static let pickMusicTitle = "Выбрать музыку"
        static let localTrackMissingTitle = "Локальный трек"
        static let removeMusicTitle = "Убрать музыку"
        static let removeMusicIcon = "xmark.circle.fill"
        static let playIcon = "play.circle"
        static let pauseIcon = "pause.circle.fill"
        static let maxSelectionCount = 30
        static let rowSpacing: CGFloat = 12
        static let thumbnailFrameSize: CGFloat = 56
        static let postcardIcon = "photo.artframe"
    }

    @StateObject private var viewModel: MemoryDetailViewModel
    @State private var pickerSelection: [PhotosPickerItem] = []
    @State private var isMusicPickerPresented = false
    @State private var isRenaming = false
    @State private var draftTitle = ""
    @State private var isPostcardPresented = false

    private let archiveService: MemoryArchiveServiceProtocol
    private let trackLibrary: any TrackLibraryServiceProtocol
    private let postcardRendering: PostcardRendering

    init(
        memoryID: Memory.ID,
        archiveService: MemoryArchiveServiceProtocol,
        mediaLoader: MediaLoading,
        trackLibrary: any TrackLibraryServiceProtocol,
        network: any NetworkServiceProtocol,
        audioDownloader: any MusicPreviewDownloading,
        postcardRendering: PostcardRendering = ImageRendererPostcardRendering()
    ) {
        self.archiveService = archiveService
        self.trackLibrary = trackLibrary
        self.postcardRendering = postcardRendering
        _viewModel = StateObject(
            wrappedValue: MemoryDetailViewModel(
                memoryID: memoryID,
                archiveService: archiveService,
                mediaLoader: mediaLoader,
                trackLibrary: trackLibrary,
                network: network,
                audioDownloader: audioDownloader
            )
        )
    }

    var body: some View {
        content
            .navigationTitle(viewModel.memory?.title ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarContent }
            .safeAreaInset(edge: .bottom) {
                if let memory = viewModel.memory, memory.generationState == .ready {
                    VStack(spacing: 10) {
                        if let url = memory.shareURL(in: archiveService.rootURL) {
                            ShareLink("Поделиться", item: url)
                        } else {
                            Text("Файл удалён. Создайте его заново.").font(.footnote)
                        }
                        Button("Сгенерировать заново") { isPostcardPresented = true }
                            .buttonStyle(.borderedProminent)
                    }
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(.regularMaterial)
                }
            }
            .background(AppColors.background.ignoresSafeArea())
            .task {
                await viewModel.load()
                await viewModel.loadLocalTracks()
            }
            .sheet(isPresented: $isMusicPickerPresented) {
                MemoryMusicPickerView(viewModel: viewModel) {
                    isMusicPickerPresented = false
                }
            }
            .navigationDestination(isPresented: $isPostcardPresented) {
                if let memory = viewModel.memory {
                    PostcardEditorView(
                        viewModel: PostcardEditorViewModel(
                            memoryID: memory.id,
                            archiveService: archiveService,
                            trackLibrary: trackLibrary,
                            rendering: postcardRendering
                        )
                    )
                }
            }
            .alert("Переименовать воспоминание", isPresented: $isRenaming) {
                TextField("Название", text: $draftTitle)
                Button("Сохранить") {
                    Task { await viewModel.rename(to: draftTitle) }
                }
                .disabled(draftTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("Отмена", role: .cancel) {}
            }
            .alert("Не удалось выполнить действие", isPresented: isImportErrorPresented) {
                Button(Constants.okTitle, role: .cancel) {}
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
    }

    // MARK: - Состояния

    @ViewBuilder
    private var content: some View {
        if let memory = viewModel.memory {
            if memory.photos.isEmpty && memory.videos.isEmpty && memory.music == nil {
                VStack {
                    EmptyStateView(
                        icon: Constants.noMediaIcon,
                        title: Constants.noMediaTitle,
                        subtitle: Constants.noMediaSubtitle
                    )
                    Button(Constants.pickMusicTitle) { isMusicPickerPresented = true }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                mediaList(memory)
            }
        } else {
            EmptyStateView(
                icon: Constants.noMediaIcon,
                title: Constants.noMediaTitle,
                subtitle: ""
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func mediaList(_ memory: Memory) -> some View {
        List {
            if !memory.photos.isEmpty {
                Section(Constants.photosSectionTitle) {
                    ForEach(memory.photos) { item in
                        MemoryMediaRow(
                            item: item,
                            fileURL: fileURL(for: item),
                            isVideo: false
                        )
                    }
                    .onMove { source, destination in
                        Task { await viewModel.movePhoto(from: source, to: destination) }
                    }
                    .onDelete { source in
                        deleteItems(source, from: memory.photos)
                    }
                }
            }
            if !memory.videos.isEmpty {
                Section(Constants.videosSectionTitle) {
                    ForEach(memory.videos) { item in
                        MemoryMediaRow(
                            item: item,
                            fileURL: fileURL(for: item),
                            isVideo: true
                        )
                    }
                    .onMove { source, destination in
                        Task { await viewModel.moveVideo(from: source, to: destination) }
                    }
                    .onDelete { source in
                        deleteItems(source, from: memory.videos)
                    }
                }
            }
            Section {
                if let music = memory.music {
                    musicSelectionRow(music)
                } else {
                    Button(Constants.pickMusicTitle) {
                        isMusicPickerPresented = true
                    }
                }
            } header: {
                Text(Constants.musicSectionTitle)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
    }

    private func deleteItems(_ offsets: IndexSet, from items: [MemoryMediaItem]) {
        Task {
            for offset in offsets {
                await viewModel.removeMedia(items[offset])
            }
        }
    }

    private func fileURL(for item: MemoryMediaItem) -> URL {
        viewModel.storageRootURL.appendingPathComponent(item.relativePath)
    }

    // MARK: - Музыка

    /// Строка выбранной композиции: название, исполнитель, прослушивание, удаление.
    private func musicSelectionRow(_ music: MemoryMusic) -> some View {
        HStack(spacing: Constants.rowSpacing) {
            VStack(alignment: .leading, spacing: 4) {
                Text(musicTitle(music))
                    .font(AppFonts.body)
                    .foregroundStyle(AppColors.textPrimary)
                    .lineLimit(1)
                Text(musicSubtitle(music))
                    .font(AppFonts.caption)
                    .foregroundStyle(AppColors.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
            if let playbackURL = musicPlaybackURL(music) {
                Button {
                    viewModel.togglePreviewPlayback(url: playbackURL)
                } label: {
                    Image(systemName: viewModel.playingPreviewURL == playbackURL
                          ? Constants.pauseIcon
                          : Constants.playIcon)
                }
                .buttonStyle(.plain)
                .foregroundStyle(AppColors.accent)
            }
            Button {
                Task { await viewModel.removeMusic() }
            } label: {
                Image(systemName: Constants.removeMusicIcon)
                    .foregroundStyle(AppColors.textSecondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Constants.removeMusicTitle)
        }
        .padding(.vertical, 4)
    }

    private func musicTitle(_ music: MemoryMusic) -> String {
        switch music {
        case .local(let trackID):
            localTrack(for: trackID)?.title ?? Constants.localTrackMissingTitle
        case .remote(_, let title, _, _, _, _):
            title
        }
    }

    private func musicSubtitle(_ music: MemoryMusic) -> String {
        switch music {
        case .local(let trackID):
            localTrack(for: trackID)?.artist ?? ""
        case .remote(_, let artistName, _, _, _, _):
            artistName
        }
    }

    /// Файл, который звучит при нажатии play: локальный трек библиотеки
    /// или скачанное превью iTunes в хранилище воспоминаний.
    private func musicPlaybackURL(_ music: MemoryMusic) -> URL? {
        switch music {
        case .local(let trackID):
            localTrack(for: trackID).flatMap { viewModel.fileURL(for: $0) }
        case .remote(_, _, _, _, _, let audioFileRelativePath):
            audioFileRelativePath.map { viewModel.storageRootURL.appendingPathComponent($0) }
        }
    }

    private func localTrack(for trackID: Memory.ID) -> Track? {
        // Memory.ID == UUID == Track.ID: совпадение идентификаторов и есть связь.
        viewModel.localTracks.first { $0.id == trackID }
    }

    // MARK: - Панель инструментов

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            PhotosPicker(
                selection: $pickerSelection,
                maxSelectionCount: Constants.maxSelectionCount,
                matching: .any(of: [.images, .videos])
            ) {
                Image(systemName: Constants.addMediaIcon)
            }
            .accessibilityLabel(Constants.addMediaTitle)
            .onChange(of: pickerSelection) { _, newItems in
                guard !newItems.isEmpty else { return }
                Task {
                    await viewModel.handleMediaSelection(newItems)
                    pickerSelection = []
                }
            }
        }
        if viewModel.memory?.photos.isEmpty == false || viewModel.memory?.videos.isEmpty == false {
            ToolbarItem(placement: .topBarLeading) {
                EditButton()
                    .accessibilityLabel(Constants.editTitle)
            }
        }
        if let memory = viewModel.memory {
            ToolbarItem(placement: .principal) {
                Button {
                    draftTitle = memory.title
                    isRenaming = true
                } label: {
                    HStack(spacing: 4) {
                        Text(memory.title).lineLimit(1)
                        Image(systemName: "pencil")
                    }
                }
                .accessibilityHint("Переименовать воспоминание")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isPostcardPresented = true
                } label: {
                    Image(systemName: Constants.postcardIcon)
                }
                .accessibilityLabel("Открыть редактор")
            }
        }
    }

    private var isImportErrorPresented: Binding<Bool> {
        Binding(
            get: { !isMusicPickerPresented && viewModel.errorMessage != nil },
            set: { isPresented in
                if !isPresented { viewModel.dismissError() }
            }
        )
    }
}

/// Строка медиа: миниатюра (даунсэмпл или кадр видео) и описание файла.
private struct MemoryMediaRow: View {
    private enum Constants {
        static let rowSpacing: CGFloat = 12
        static let textSpacing: CGFloat = 4
    }

    let item: MemoryMediaItem
    let fileURL: URL
    let isVideo: Bool

    var body: some View {
        HStack(spacing: Constants.rowSpacing) {
            MemoryMediaThumbnail(fileURL: fileURL, isVideo: isVideo)
            VStack(alignment: .leading, spacing: Constants.textSpacing) {
                Text(fileName)
                    .font(AppFonts.body)
                    .foregroundStyle(AppColors.textPrimary)
                    .lineLimit(1)
                Text(metaDescription)
                    .font(AppFonts.caption)
                    .foregroundStyle(AppColors.textSecondary)
            }
        }
        .padding(.vertical, 4)
    }

    private var fileName: String {
        (item.relativePath as NSString).lastPathComponent
    }

    private var metaDescription: String {
        if isVideo, let duration = item.duration {
            let totalSeconds = Int(duration.rounded())
            return String(format: "%d:%02d", totalSeconds / 60, totalSeconds % 60)
        }
        if let byteSize = item.byteSize {
            return ByteCountFormatter.string(fromByteCount: byteSize, countStyle: .file)
        }
        return ""
    }
}