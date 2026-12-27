//
//  TrackListView.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 02.12.2026.
//

import SwiftUI
import Combine
import Foundation

private enum Constants {
    static let title = "Библиотека"
    static let selectionTitleFormat = "Выбрано: %d"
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
    static let playerAnimationDuration: Double = 0.24
    static let rowHighlightRadius: CGFloat = 12
    static let rowHighlightOpacity: Double = 0.18
    /// Пауза, за которую строка успевает свернуть свайп до показа системного alert.
    static let swipeCollapseDelay: Duration = .milliseconds(350)
}

struct TrackListView<VM: TrackListViewModelProtocol>: View {
    @ObservedObject var viewModel: VM
    let player: AudioPreviewPlayer
    let onPreviewTrack: (Track) -> Void
    var favoritesOnly = false
    var onFindMetadata: ((Track) -> Void)?
    var onRestoreMetadata: ((Track) -> Void)?
    @State private var isDeleteAlertPresented = false
    @State private var query = ""

    var body: some View {
        content
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Трек или исполнитель")
            .onChange(of: query) {
                if viewModel.isSelectionMode { viewModel.clearSelectedTracks() }
            }
            .toolbar { toolbarContent }
            .background(AppColors.background.ignoresSafeArea())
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
            .alert(Constants.importErrorTitle, isPresented: isImportErrorPresented) {
                Button(Constants.okTitle, role: .cancel) {}
            } message: {
                Text(viewModel.importErrorMessage ?? "")
            }
            .onDisappear { player.stop() }
    }

    private var navigationTitle: String {
        guard viewModel.isSelectionMode else { return Constants.title }
        return String(format: Constants.selectionTitleFormat, viewModel.selectedTrackIDs.count)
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
        let results = tracks.matching(query)
        return List(results) { track in
            trackRow(track)
            .contextMenu {
                if !viewModel.isSelectionMode, track.canEditMetadata, let onFindMetadata {
                    Button(track.metadata == nil ? "Найти данные" : "Найти другие данные", systemImage: "sparkles") {
                        onFindMetadata(track)
                    }
                    if track.metadata != nil, let onRestoreMetadata {
                        Button("Восстановить исходные данные", systemImage: "arrow.uturn.backward") {
                            onRestoreMetadata(track)
                        }
                    }
                }
            }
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
        .overlay {
            if results.isEmpty { ContentUnavailableView.search(text: query) }
        }
        .animation(.easeInOut(duration: Constants.deletionAnimationDuration), value: tracks)
    }

    private func trackRow(_ track: Track) -> some View {
        let isActive = player.activeTrackID == track.id
        let isHighlighted = viewModel.selectedTrackIDs.contains(track.id) || isActive

        return VStack(spacing: 0) {
            TrackRowView(
                track: track,
                isSelected: isHighlighted,
                onTap: { didTapTrack(track) },
                onFavorite: { toggleFavorite(track) },
                showsHighlight: false
            )

            if track.needsMetadata, !viewModel.isSelectionMode, let onFindMetadata {
                Button { onFindMetadata(track) } label: {
                    Label("Найти данные", systemImage: "sparkles")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(AppColors.accent.opacity(0.12), in: Capsule())
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .foregroundStyle(AppColors.accent)
                .padding(.leading, 76)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if isActive {
                InlineTrackPlayerView(player: player)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Constants.rowHighlightRadius))
        .background {
            RoundedRectangle(cornerRadius: Constants.rowHighlightRadius)
                .fill(AppColors.accent.opacity(isHighlighted ? Constants.rowHighlightOpacity : 0))
        }
        .animation(playerAnimation, value: isActive)
    }

    // MARK: - Действия

    private var playerAnimation: Animation {
        .easeInOut(duration: Constants.playerAnimationDuration)
    }

    private func didTapTrack(_ track: Track) {
        guard !viewModel.isSelectionMode else {
            withAnimation(.easeInOut(duration: Constants.selectionAnimationDuration)) {
                viewModel.toggleSelection(for: track)
            }
            return
        }
        withAnimation(playerAnimation) {
            onPreviewTrack(track)
        }
    }

    private func toggleFavorite(_ track: Track) {
        Task {
            await viewModel.toggleFavorite(for: track)
            guard favoritesOnly else { return }
            let isStillFavorite = viewModel.state.favorites.contains(where: { $0.id == track.id })
            if viewModel.selectedTrackIDs.contains(track.id), !isStillFavorite {
                viewModel.toggleSelection(for: track)
            }
            if player.activeTrackID == track.id, !isStillFavorite {
                withAnimation(playerAnimation) {
                    player.stop()
                }
            }
        }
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
        if let activeTrackID = player.activeTrackID,
           viewModel.selectedTrackIDs.contains(activeTrackID) {
            withAnimation(playerAnimation) {
                player.stop()
            }
        }
        Task { await viewModel.confirmDeletion() }
    }
}

// MARK: - Превью

#Preview("Список") {
    TrackListView(viewModel: TrackListViewModelMock(), player: AudioPreviewPlayer(), onPreviewTrack: { _ in })
}

#Preview("Загрузка") {
    TrackListView(viewModel: TrackListViewModelMock(state: .loading), player: AudioPreviewPlayer(), onPreviewTrack: { _ in })
}

#Preview("Пусто") {
    TrackListView(viewModel: TrackListViewModelMock(state: .empty), player: AudioPreviewPlayer(), onPreviewTrack: { _ in })
}
