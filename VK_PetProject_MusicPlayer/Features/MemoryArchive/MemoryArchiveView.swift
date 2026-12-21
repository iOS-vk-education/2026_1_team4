//
//  MemoryArchiveView.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import SwiftUI

struct MemoryArchiveView<VM: MemoryArchiveViewModelProtocol>: View {
    @StateObject private var viewModel: VM
    private let archiveService: MemoryArchiveServiceProtocol
    private let mediaLoader: MediaLoading
    private let trackLibrary: any TrackLibraryServiceProtocol
    private let network: any NetworkServiceProtocol
    private let audioDownloader: any MusicPreviewDownloading
    @State private var path: [Memory.ID] = []
    @State private var isCreating = false
    @State private var pendingDeletion: Memory?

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
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                if case .content = viewModel.state {
                    Picker("Статус", selection: $viewModel.filter) {
                        Text("Все").tag(nil as Memory.GenerationState?)
                        Text("Готовые").tag(Memory.GenerationState.ready as Memory.GenerationState?)
                        Text("Черновики").tag(Memory.GenerationState.draft as Memory.GenerationState?)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)
                }
                content
            }
            .navigationTitle("Воспоминания")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        creationOptions
                    } label: {
                        Label("Создать", systemImage: "plus")
                    }
                    .disabled(isCreating || viewModel.state == .loading)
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
        .alert("Удалить воспоминание?", isPresented: Binding(
            get: { pendingDeletion != nil },
            set: { if !$0 { pendingDeletion = nil } }
        ), presenting: pendingDeletion) { memory in
            Button("Удалить", role: .destructive) {
                Task { await viewModel.deleteMemory(id: memory.id) }
            }
            Button("Отмена", role: .cancel) {}
        } message: { memory in
            Text("«\(memory.title)» и связанные файлы будут удалены.")
        }
    }

    @ViewBuilder
    private var creationOptions: some View {
        Button("Фотооткрытка", systemImage: "photo") { createMemory(kind: .postcard) }
        Button("Видео", systemImage: "video") { createMemory(kind: .video) }
    }

    private var createButton: some View {
        Menu {
            creationOptions
        } label: {
            Label("Создать", systemImage: "plus")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(isCreating)
        .padding()
    }

    private func createMemory(kind: MemoryKind) {
        guard !isCreating else { return }
        isCreating = true
        Task {
            defer { isCreating = false }
            if let id = await viewModel.createMemory(kind: kind) {
                path.append(id)
            }
        }
    }

    // MARK: - Состояния

    @ViewBuilder
    private var content: some View {
        switch viewModel.visibleState {
        case .loading:
            VStack(spacing: 12) {
                ProgressView()
                Text("Загружаем воспоминания…")
                    .font(AppFonts.caption)
                    .foregroundStyle(AppColors.textSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .empty:
            VStack {
                EmptyStateView(
                    icon: "photo.stack",
                    title: String(localized: "Создайте первое воспоминание"),
                    subtitle: String(localized: "Выберите фотооткрытку или видео, добавьте фото и музыку.")
                )
                .multilineTextAlignment(.center)
                .padding()
                createButton
            }
        case .error(let message):
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 44, height: 44)
                    .foregroundStyle(AppColors.textSecondary)
                Text(message)
                    .font(AppFonts.body)
                    .foregroundStyle(AppColors.textPrimary)
                    .multilineTextAlignment(.center)
                Button("Повторить") {
                    Task { await viewModel.loadMemories() }
                }
                .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .content(let memories):
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    ForEach(memories) { memory in
                        NavigationLink(value: memory.id) {
                            MemoryCardView(memory: memory, rootURL: archiveService.rootURL)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            if let url = memory.shareURL(in: archiveService.rootURL) {
                                ShareLink(item: url) {
                                    Label("Поделиться", systemImage: "square.and.arrow.up")
                                }
                            }
                            Button("Удалить", systemImage: "trash", role: .destructive) {
                                pendingDeletion = memory
                            }
                        }
                        .accessibilityAction(named: "Удалить") { pendingDeletion = memory }
                    }
                }
                .padding()
            }
            .overlay {
                if memories.isEmpty {
                    ContentUnavailableView("Нет воспоминаний с этим статусом", systemImage: "rectangle.stack")
                }
            }
            .safeAreaInset(edge: .bottom) {
                createButton.background(.regularMaterial)
            }
        }
    }
}

// MARK: - Превью

#Preview("Карточки") {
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