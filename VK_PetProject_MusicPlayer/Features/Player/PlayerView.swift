//
//  PlayerView.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 04.12.2026.
//

import SwiftUI
import Combine

private enum Constants {
    static let title = "Сейчас играет"
    static let closeIcon = "xmark.circle.fill"
    static let closeLabel = "Закрыть"
    static let placeholderIcon = "music.note"
    static let sectionSpacing: CGFloat = 24
    static let textSpacing: CGFloat = 4
    static let horizontalPadding: CGFloat = 24
    static let artworkRadius: CGFloat = 16
    static let placeholderIconSize: CGFloat = 64
}

struct PlayerView<VM: PlayerViewModelProtocol>: View {
    @StateObject private var viewModel: VM
    @Environment(\.dismiss) private var dismiss

    init(viewModel: VM) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: Constants.sectionSpacing) {
                artwork
                trackInfo
                PlaybackProgressView(
                    progress: viewModel.progress,
                    currentTimeText: viewModel.currentTimeText,
                    durationText: viewModel.durationText,
                    onScrubChanged: viewModel.scrubChanged,
                    onScrubEnded: viewModel.scrubEnded
                )
                PlayerControlsView(
                    isPlaying: viewModel.isPlaying,
                    onBackward: viewModel.backwardTapped,
                    onPlayPause: viewModel.playPauseTapped,
                    onForward: viewModel.forwardTapped
                )
                Spacer()
            }
            .padding(.horizontal, Constants.horizontalPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(AppColors.background.ignoresSafeArea())
            .navigationTitle(Constants.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: { dismiss() }) {
                        Image(systemName: Constants.closeIcon)
                            .foregroundStyle(AppColors.textSecondary)
                    }
                    .accessibilityLabel(Constants.closeLabel)
                }
            }
            .onAppear { viewModel.onAppear() }
        }
        .tint(AppColors.accent)
    }

    private var artwork: some View {
        RoundedRectangle(cornerRadius: Constants.artworkRadius)
            .fill(AppColors.artworkPlaceholder)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                Image(systemName: Constants.placeholderIcon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: Constants.placeholderIconSize, height: Constants.placeholderIconSize)
                    .foregroundStyle(AppColors.textSecondary)
            }
    }

    private var trackInfo: some View {
        VStack(spacing: Constants.textSpacing) {
            Text(viewModel.title)
                .font(AppFonts.title)
                .foregroundStyle(AppColors.textPrimary)
                .lineLimit(1)
            Text(viewModel.artist)
                .font(AppFonts.body)
                .foregroundStyle(AppColors.textSecondary)
                .lineLimit(1)
        }
    }
}

// MARK: - Превью

#Preview("Играет") {
    PlayerView(viewModel: PlayerViewModelMock())
}

#Preview("Пауза") {
    PlayerView(viewModel: PlayerViewModelMock(isPlaying: false))
}
