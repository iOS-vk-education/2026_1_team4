//
//  TrackListView.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 02.12.2026.
//

import SwiftUI
import Combine
import Foundation
import UniformTypeIdentifiers

private enum Constants {
    static let title = "Библиотека"
    static let selectionTitleFormat = "Выбрано: %d"
    static let addTitle = "Добавить MP3"
    static let addIcon = "plus"
    static let selectTitle = "Выбрать"
    static let doneTitle = "Готово"
    static let deleteTitle = "Удалить"
    static let deleteIcon = "trash"
    static let deleteTint = Color.red
    static let deleteConfirmationTitle = "Удалить треки?"
    static let deleteConfirmationMessage = "Треки будут удалены из библиотеки. Отменить это действие нельзя."
    static let cancelTitle = "Отмена"
    static let importErrorTitle = "Ошибка импорта"
    static let okTitle = "OK"
    static let loadingText = "Загружаем треки…"
    static let emptyTitle = "Пока пусто"
    static let emptySubtitle = "Треки не найдены"
    static let retryTitle = "Повторить"
    static let emptyIcon = "music.note.list"
    static let errorIcon = "exclamationmark.triangle"
    static let emptyIconSize: CGFloat = 44
    static let spacing: CGFloat = 12
    static let deletionAnimationDuration: Double = 0.25
    static let selectionAnimationDuration: Double = 0.25
    /// Пауза, за которую строка успевает свернуть свайп до показа системного alert.
    static let swipeCollapseDelay: Duration = .milliseconds(350)
}

struct TrackListView<VM: TrackListViewModelProtocol>: View {
    @StateObject private var viewModel: VM
    @State private var favoritesOnly = false
    private let onPreviewTrack: (Track) -> Void
    @State private var isDeleteAlertPresented = false
    @State private var isImporterPresented = false

    init(viewModel: VM, onPreviewTrack: @escaping (Track) -> Void) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.onPreviewTrack = onPreviewTrack
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Раздел библиотеки", selection: $favoritesOnly) {
                    Text("Треки").tag(false)
                    Text("Избранное").tag(true)
                }
                .pickerStyle(.segmented)
                .padding()
                .disabled(viewModel.isSelectionMode)

                content
            }
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarContent }
            .background(AppColors.background.ignoresSafeArea())
            .task { await viewModel.loadTracks() }
        }
        .tint(AppColors.accent)
        .alert(Constants.deleteConfirmationTitle, isPresented: $isDeleteAlertPresented) {
            Button(Constants.deleteTitle, role: .destructive) {
                confirmDeletion()
            }
            Button(Constants.cancelTitle, role: .cancel) {
                viewModel.clearSelectedTracks()
            }
        } message: {
            Text(Constants.deleteConfirmationMessage)
        }
        .fileImporter(
            isPresented: $isImporterPresented,
            allowedContentTypes: [.mp3],
            allowsMultipleSelection: false
        ) { result in
            Task { await viewModel.handleImportSelection(result) }
        }
        .alert(Constants.importErrorTitle, isPresented: isImportErrorPresented) {
            Button(Constants.okTitle, role: .cancel) {}
        } message: {
            Text(viewModel.importErrorMessage ?? "")
        }
    }

    private var navigationTitle: String {
        guard viewModel.isSelectionMode else { return Constants.title }
        return String(format: Constants.selectionTitleFormat, viewModel.selectedTrackIDs.count)
    }

    private var selectedTrackBinding: Binding<Track?> {
        Binding(
            get: { viewModel.selectedTrack },
            set: { newValue in
                if newValue == nil { viewModel.clearSelection() }
            }
        )
    }

    private var isImportErrorPresented: Binding<Bool> {
        Binding(
            get: { viewModel.importErrorMessage != nil },
            set: { isPresented in
                if !isPresented { viewModel.dismissImportError() }
            }
        )
    }

    // MARK: - Навигация

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if showsAddButton {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isImporterPresented = true
                } label: {
                    Image(systemName: Constants.addIcon)
                }
                .accessibilityLabel(Constants.addTitle)
            }
        }
        if isContentState && (!favoritesOnly || !viewModel.state.favorites.isEmpty || viewModel.isSelectionMode) {
            ToolbarItem(placement: .topBarTrailing) {
                Button(viewModel.isSelectionMode ? Constants.doneTitle : Constants.selectTitle) {
                    viewModel.toggleSelectionMode()
                }
            }
        }
        if viewModel.isSelectionMode {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    requestDeletionOfSelection()
                } label: {
                    Image(systemName: Constants.deleteIcon)
                        .foregroundStyle(AppColors.accent)
                }
                .disabled(viewModel.selectedTrackIDs.isEmpty)
                .accessibilityLabel(Constants.deleteTitle)
            }
        }
    }

    private var isContentState: Bool {
        if case .content = viewModel.state { return true }
        return false
    }

    private var showsAddButton: Bool {
        guard !viewModel.isSelectionMode else { return false }
        switch viewModel.state {
        case .content, .empty: return true
        case .loading, .error: return false
        }
    }

    // MARK: - Состояния

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .loading:
            loadingView
        case .empty where favoritesOnly, .content where favoritesOnly:
            FavoritesView(tracks: viewModel.state.favorites, list: tracksList)
        case .empty:
            EmptyStateView(
                icon: Constants.emptyIcon,
                title: Constants.emptyTitle,
                subtitle: Constants.emptySubtitle
            )
        case .error(let message):
            errorView(message: message)
        case .content(let tracks):
            tracksList(tracks)
        }
    }

    private var loadingView: some View {
        VStack(spacing: Constants.spacing) {
            ProgressView()
            Text(Constants.loadingText)
                .font(AppFonts.caption)
                .foregroundStyle(AppColors.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func errorView(message: String) -> some View {
        VStack(spacing: Constants.spacing) {
            Image(systemName: Constants.errorIcon)
                .resizable()
                .scaledToFit()
                .frame(width: Constants.emptyIconSize, height: Constants.emptyIconSize)
                .foregroundStyle(AppColors.textSecondary)
            Text(message)
                .font(AppFonts.body)
                .foregroundStyle(AppColors.textPrimary)
                .multilineTextAlignment(.center)
            Button(Constants.retryTitle) {
                Task { await viewModel.loadTracks() }
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func tracksList(_ tracks: [Track]) -> some View {
        List(tracks) { track in
            TrackRowView(
                track: track,
                isSelected: viewModel.selectedTrackIDs.contains(track.id) || viewModel.selectedTrack?.id == track.id,
                onTap: { didTapTrack(track) },
                onFavorite: {
                    Task {
                        await viewModel.toggleFavorite(for: track)
                        if favoritesOnly, viewModel.selectedTrackIDs.contains(track.id),
                           !viewModel.state.favorites.contains(where: { $0.id == track.id }) {
                            viewModel.toggleSelection(for: track)
                        }
                    }
                }
            )
            .listRowBackground(AppColors.surface)
            .listRowSeparatorTint(AppColors.separator)
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button {
                    requestDeletion(of: track, afterSwipe: true)
                } label: {
                    Label(Constants.deleteTitle, systemImage: Constants.deleteIcon)
                }
                .tint(Constants.deleteTint)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .animation(.easeInOut(duration: Constants.deletionAnimationDuration), value: tracks)
    }

    // MARK: - Действия

    private func didTapTrack(_ track: Track) {
        guard !viewModel.isSelectionMode else {
            withAnimation(.easeInOut(duration: Constants.selectionAnimationDuration)) {
                viewModel.toggleSelection(for: track)
            }
            return
        }
        viewModel.didSelectTrack(track)
        onPreviewTrack(track)
    }

    private func requestDeletion(of track: Track, afterSwipe: Bool) {
        Task { @MainActor in
            if afterSwipe {
                try? await Task.sleep(for: Constants.swipeCollapseDelay)
            }
            viewModel.selectForDeletion(track)
            isDeleteAlertPresented = true
        }
    }

    private func requestDeletionOfSelection() {
        guard !viewModel.selectedTrackIDs.isEmpty else { return }
        isDeleteAlertPresented = true
    }

    private func confirmDeletion() {
        Task { await viewModel.confirmDeletion() }
    }
}

// MARK: - Превью

#Preview("Список") {
    TrackListView(viewModel: TrackListViewModelMock(), onPreviewTrack: { _ in })
}

#Preview("Загрузка") {
    TrackListView(viewModel: TrackListViewModelMock(state: .loading), onPreviewTrack: { _ in })
}

#Preview("Пусто") {
    TrackListView(viewModel: TrackListViewModelMock(state: .empty), onPreviewTrack: { _ in })
}
