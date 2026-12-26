//
//  InlineTrackPlayerView.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 26.12.2026.
//

import SwiftUI

/// Встроенная панель активного трека под его строкой в библиотеке.
struct InlineTrackPlayerView: View {
    private enum Constants {
        static let spacing: CGFloat = 10
        static let horizontalPadding: CGFloat = 16
        static let bottomPadding: CGFloat = 10
        static let buttonSize: CGFloat = 44
        static let iconSize: CGFloat = 15
        static let minimumSliderSpan: TimeInterval = 0.001
    }

    let player: AudioPreviewPlayer

    @State private var isScrubbing = false
    @State private var scrubTime: TimeInterval = 0

    private var duration: TimeInterval {
        max(player.duration, 0)
    }

    private var displayedTime: TimeInterval {
        let value = isScrubbing ? scrubTime : player.currentTime
        return min(max(value, 0), duration)
    }

    private var sliderValue: Binding<TimeInterval> {
        Binding(
            get: { displayedTime },
            set: { newValue in
                scrubTime = min(max(newValue, 0), duration)
                isScrubbing = true
            }
        )
    }

    var body: some View {
        HStack(spacing: Constants.spacing) {
            playPauseButton

            Slider(
                value: sliderValue,
                in: 0...max(duration, Constants.minimumSliderSpan),
                onEditingChanged: handleEditingChanged
            )
            .tint(AppColors.accent)
            .disabled(duration <= 0)
            .accessibilityLabel(Text("Прогресс трека"))
            .accessibilityValue(
                Text("\(displayedTime.formattedTimecode()) из \(duration.formattedTimecode())")
            )

            Text("\(displayedTime.formattedTimecode()) / \(duration.formattedTimecode())")
                .font(AppFonts.timecode)
                .foregroundStyle(AppColors.textSecondary)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, Constants.horizontalPadding)
        .padding(.bottom, Constants.bottomPadding)
    }

    private var playPauseButton: some View {
        Button {
            Task {
                await player.togglePlayback()
            }
        } label: {
            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: Constants.iconSize, weight: .semibold))
                .foregroundStyle(AppColors.accent)
                .frame(width: Constants.buttonSize, height: Constants.buttonSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(player.isPlaying ? "Пауза" : "Воспроизвести"))
    }

    private func handleEditingChanged(_ editing: Bool) {
        if editing {
            // Если setter слайдера ещё не сработал, стартуем с текущей позиции трека.
            if !isScrubbing {
                scrubTime = player.currentTime
                isScrubbing = true
            }
        } else if isScrubbing {
            let target = scrubTime
            Task {
                await player.seek(to: target)
                isScrubbing = false
            }
        }
    }
}
