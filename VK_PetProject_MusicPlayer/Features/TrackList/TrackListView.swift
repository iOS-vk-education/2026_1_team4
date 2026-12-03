//
//  TrackListView.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 02.12.2026.
//

import SwiftUI
import Combine

private enum Constants {
    static let title = "Библиотека"
    static let loadingText = "Загружаем треки…"
    static let emptyTitle = "Пока пусто"
    static let emptySubtitle = "Треки не найдены"
    static let retryTitle = "Повторить"
    static let emptyIcon = "music.note.list"
    static let errorIcon = "exclamationmark.triangle"
    static let emptyIconSize: CGFloat = 44
    static let spacing: CGFloat = 12
}

struct TrackListView<VM: TrackListViewModelProtocol>: View {
    @StateObject private var viewModel: VM
    private let playerService: any PlayerServiceProtocol

    init(viewModel: VM, playerService: any PlayerServiceProtocol) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.playerService = playerService
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(Constants.title)
                .background(AppColors.background.ignoresSafeArea())
                .task { await viewModel.loadTracks() }
        }
        .tint(AppColors.accent)
        .sheet(item: selectedTrackBinding) { track in
            PlayerView(viewModel: PlayerViewModel(track: track, playerService: playerService))
        }
    }

    private var selectedTrackBinding: Binding<Track?> {
        Binding(
            get: { viewModel.selectedTrack },
            set: { newValue in
                if newValue == nil { viewModel.clearSelection() }
            }
        )
    }

    // MARK: - Состояния

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .loading:
            loadingView
        case .empty:
            emptyView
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

    private var emptyView: some View {
        VStack(spacing: Constants.spacing) {
            Image(systemName: Constants.emptyIcon)
                .resizable()
                .scaledToFit()
                .frame(width: Constants.emptyIconSize, height: Constants.emptyIconSize)
                .foregroundStyle(AppColors.textSecondary)
            Text(Constants.emptyTitle)
                .font(AppFonts.title)
                .foregroundStyle(AppColors.textPrimary)
            Text(Constants.emptySubtitle)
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
                isSelected: viewModel.selectedTrack?.id == track.id
            )
            .onTapGesture { viewModel.didSelectTrack(track) }
            .listRowBackground(AppColors.surface)
            .listRowSeparatorTint(AppColors.separator)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }


}

// MARK: - Превью

#Preview("Список") {
    TrackListView(viewModel: TrackListViewModelMock(), playerService: PlayerServiceMock())
}

#Preview("Загрузка") {
    TrackListView(viewModel: TrackListViewModelMock(state: .loading), playerService: PlayerServiceMock())
}

#Preview("Пусто") {
    TrackListView(viewModel: TrackListViewModelMock(state: .empty), playerService: PlayerServiceMock())
}
