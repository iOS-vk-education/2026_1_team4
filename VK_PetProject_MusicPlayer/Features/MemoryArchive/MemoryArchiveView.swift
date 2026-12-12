//
//  MemoryArchiveView.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import SwiftUI

// На уровне файла, а не внутри дженерика: static stored properties
// в generic-типах запрещены (образец — TrackListView.swift:13).
private enum Constants {
    static let title = "Воспоминания"
    static let addTitle = "Новое воспоминание"
    static let addIcon = "plus"
    static let postcardTitle = "Фотооткрытка"
    static let videoTitle = "Видео"
    static let cancelTitle = "Отмена"
    static let deleteTitle = "Удалить"
    static let deleteIcon = "trash"
    static let deleteTint = Color.red
    static let retryTitle = "Повторить"
    static let emptyTitle = "Пока пусто"
    static let emptySubtitle = "Создайте первое воспоминание"
    static let emptyIcon = "photo.stack"
    static let errorIcon = "exclamationmark.triangle"
    static let loadingText = "Загружаем воспоминания…"
    static let spacing: CGFloat = 12
    static let kindRowSpacing: CGFloat = 4
}

struct MemoryArchiveView<VM: MemoryArchiveViewModelProtocol>: View {
    @StateObject private var viewModel: VM
    private let archiveService: MemoryArchiveServiceProtocol
    private let mediaLoader: MediaLoading
    private let trackLibrary: any TrackLibraryServiceProtocol
    private let network: any NetworkServiceProtocol
    private let audioDownloader: any MusicPreviewDownloading
    @State private var isCreateAlertPresented = false
    @State private var newMemoryTitle = ""

    init(
        viewModel: VM,
        archiveService: MemoryArchiveServiceProtocol,
        mediaLoader: MediaLoading,
        trackLibrary: any TrackLibraryServiceProtocol,
        network: any NetworkServiceProtocol,
        audioDownloader: any MusicPreviewDownloading
    ) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.archiveService = archiveService
        self.mediaLoader = mediaLoader
        self.trackLibrary = trackLibrary
        self.network = network
        self.audioDownloader = audioDownloader
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(Constants.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            isCreateAlertPresented = true
                        } label: {
                            Image(systemName: Constants.addIcon)
                        }
                        .accessibilityLabel(Constants.addTitle)
                    }
                }
                .background(AppColors.background.ignoresSafeArea())
                .task { await viewModel.loadMemories() }
                .navigationDestination(for: Memory.ID.self) { memoryID in
                    MemoryDetailView(
                        memoryID: memoryID,
                        archiveService: archiveService,
                        mediaLoader: mediaLoader,
                        trackLibrary: trackLibrary,
                        network: network,
                        audioDownloader: audioDownloader
                    )
                }
        }
        .tint(AppColors.accent)
        .alert(Constants.addTitle, isPresented: $isCreateAlertPresented) {
            TextField("Название", text: $newMemoryTitle)
            Button(Constants.postcardTitle) {
                createMemory(kind: .postcard)
            }
            Button(Constants.videoTitle) {
                createMemory(kind: .video)
            }
            Button(Constants.cancelTitle, role: .cancel) {
                newMemoryTitle = ""
            }
        }
    }

    private func createMemory(kind: MemoryKind) {
        Task {
            await viewModel.createMemory(title: newMemoryTitle, kind: kind)
            newMemoryTitle = ""
        }
    }

    // MARK: - Состояния

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .loading:
            VStack(spacing: Constants.spacing) {
                ProgressView()
                Text(Constants.loadingText)
                    .font(AppFonts.caption)
                    .foregroundStyle(AppColors.textSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .empty:
            EmptyStateView(
                icon: Constants.emptyIcon,
                title: Constants.emptyTitle,
                subtitle: Constants.emptySubtitle
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .error(let message):
            VStack(spacing: Constants.spacing) {
                Image(systemName: Constants.errorIcon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 44, height: 44)
                    .foregroundStyle(AppColors.textSecondary)
                Text(message)
                    .font(AppFonts.body)
                    .foregroundStyle(AppColors.textPrimary)
                    .multilineTextAlignment(.center)
                Button(Constants.retryTitle) {
                    Task { await viewModel.loadMemories() }
                }
                .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .content(let memories):
            memoriesList(memories)
        }
    }

    private func memoriesList(_ memories: [Memory]) -> some View {
        List(memories) { memory in
            NavigationLink(value: memory.id) {
                MemoryRowView(memory: memory)
            }
            .listRowBackground(AppColors.surface)
            .listRowSeparatorTint(AppColors.separator)
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button {
                    Task { await viewModel.deleteMemory(id: memory.id) }
                } label: {
                    Label(Constants.deleteTitle, systemImage: Constants.deleteIcon)
                }
                .tint(Constants.deleteTint)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }
}

/// Строка воспоминания в списке архива.
private struct MemoryRowView: View {
    private enum Constants {
        static let spacing: CGFloat = 4
        static let postcardIcon = "photo"
        static let videoIcon = "video"
        static let postcardTitle = "Фотооткрытка"
        static let videoTitle = "Видео"
    }

    let memory: Memory

    var body: some View {
        HStack(spacing: Constants.spacing) {
            Image(systemName: memory.kind == .postcard ? Constants.postcardIcon : Constants.videoIcon)
                .foregroundStyle(AppColors.textSecondary)
            VStack(alignment: .leading, spacing: Constants.spacing) {
                Text(memory.title)
                    .font(AppFonts.bodyEmphasized)
                    .foregroundStyle(AppColors.textPrimary)
                Text(memory.kind == .postcard ? Constants.postcardTitle : Constants.videoTitle)
                    .font(AppFonts.caption)
                    .foregroundStyle(AppColors.textSecondary)
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Превью

#Preview("Список") {
    MemoryArchiveView(
        viewModel: MemoryArchiveViewModelMock(),
        archiveService: MemoryArchiveServiceMock(),
        mediaLoader: PhotosMediaLoaderMock(),
        trackLibrary: TrackLibraryServiceMock(result: .success([]), delay: .zero),
        network: NetworkServiceMock(),
        audioDownloader: MusicPreviewDownloaderMock()
    )
}

#Preview("Пусто") {
    MemoryArchiveView(
        viewModel: MemoryArchiveViewModelMock(state: .empty),
        archiveService: MemoryArchiveServiceMock(),
        mediaLoader: PhotosMediaLoaderMock(),
        trackLibrary: TrackLibraryServiceMock(result: .success([]), delay: .zero),
        network: NetworkServiceMock(),
        audioDownloader: MusicPreviewDownloaderMock()
    )
}