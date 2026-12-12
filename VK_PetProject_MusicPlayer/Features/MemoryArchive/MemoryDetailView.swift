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
        static let addMediaIcon = "plus"
        static let editTitle = "Изменить"
        static let editIcon = "pencil"
        static let importErrorTitle = "Ошибка импорта"
        static let okTitle = "OK"
        static let cancelTitle = "Отмена"
        static let noMediaTitle = "Медиа пока нет"
        static let noMediaSubtitle = "Добавьте фото или видео кнопкой +"
        static let noMediaIcon = "photo.on.rectangle.angled"
        static let maxSelectionCount = 30
        static let rowSpacing: CGFloat = 12
        static let thumbnailFrameSize: CGFloat = 56
    }

    @StateObject private var viewModel: MemoryDetailViewModel
    @State private var pickerSelection: [PhotosPickerItem] = []

    init(memoryID: Memory.ID, archiveService: MemoryArchiveServiceProtocol, mediaLoader: MediaLoading) {
        _viewModel = StateObject(
            wrappedValue: MemoryDetailViewModel(
                memoryID: memoryID,
                archiveService: archiveService,
                mediaLoader: mediaLoader
            )
        )
    }

    var body: some View {
        content
            .navigationTitle(viewModel.memory?.title ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarContent }
            .background(AppColors.background.ignoresSafeArea())
            .task { await viewModel.load() }
            .alert(Constants.importErrorTitle, isPresented: isImportErrorPresented) {
                Button(Constants.okTitle, role: .cancel) {}
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
    }

    // MARK: - Состояния

    @ViewBuilder
    private var content: some View {
        if let memory = viewModel.memory {
            if memory.photos.isEmpty && memory.videos.isEmpty {
                EmptyStateView(
                    icon: Constants.noMediaIcon,
                    title: Constants.noMediaTitle,
                    subtitle: Constants.noMediaSubtitle
                )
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
    }

    private var isImportErrorPresented: Binding<Bool> {
        Binding(
            get: { viewModel.errorMessage != nil },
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