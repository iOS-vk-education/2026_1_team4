//
//  PlayerControlsView.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 04.12.2026.
//

import SwiftUI
import Combine

struct PlayerControlsView: View {
    let isPlaying: Bool
    let onBackward: () -> Void
    let onPlayPause: () -> Void
    let onForward: () -> Void

    var body: some View {
        HStack(spacing: Constants.spacing) {
            Button(action: onBackward) {
                Image(systemName: Constants.backwardIcon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: Constants.skipIconSize, height: Constants.skipIconSize)
                    .foregroundStyle(AppColors.textPrimary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Constants.backwardLabel)

            Button(action: onPlayPause) {
                Image(systemName: isPlaying ? Constants.pauseIcon : Constants.playIcon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: Constants.playIconSize, height: Constants.playIconSize)
                    .foregroundStyle(AppColors.accent)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isPlaying ? Constants.pauseLabel : Constants.playLabel)

            Button(action: onForward) {
                Image(systemName: Constants.forwardIcon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: Constants.skipIconSize, height: Constants.skipIconSize)
                    .foregroundStyle(AppColors.textPrimary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Constants.forwardLabel)
        }
    }

    private enum Constants {
        static let spacing: CGFloat = 40
        static let playIconSize: CGFloat = 64
        static let skipIconSize: CGFloat = 30
        static let backwardIcon = "gobackward.15"
        static let forwardIcon = "goforward.15"
        static let playIcon = "play.circle.fill"
        static let pauseIcon = "pause.circle.fill"
        static let playLabel = "Воспроизвести"
        static let pauseLabel = "Пауза"
        static let backwardLabel = "Назад на 15 секунд"
        static let forwardLabel = "Вперёд на 15 секунд"
    }
}

#Preview {
    PlayerControlsView(
        isPlaying: true,
        onBackward: {},
        onPlayPause: {},
        onForward: {}
    )
    .padding()
}
