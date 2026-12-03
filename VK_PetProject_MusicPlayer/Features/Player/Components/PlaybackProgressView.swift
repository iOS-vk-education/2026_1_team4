//
//  PlaybackProgressView.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 04.12.2026.
//

import SwiftUI
import Combine

struct PlaybackProgressView: View {
    let progress: Double
    let currentTimeText: String
    let durationText: String
    let onScrubChanged: (Double) -> Void
    let onScrubEnded: () -> Void

    var body: some View {
        VStack(spacing: Constants.spacing) {
            Slider(
                value: Binding(get: { progress }, set: { onScrubChanged($0) }),
                in: Constants.progressRange,
                onEditingChanged: { isEditing in
                    if !isEditing { onScrubEnded() }
                }
            )
            .tint(AppColors.accent)

            HStack {
                Text(currentTimeText)
                Spacer()
                Text(durationText)
            }
            .font(AppFonts.timecode)
            .foregroundStyle(AppColors.textSecondary)
        }
    }

    private enum Constants {
        static let spacing: CGFloat = 4
        static let progressRange: ClosedRange<Double> = 0...1
    }
}

#Preview {
    PlaybackProgressView(
        progress: 0.35,
        currentTimeText: "1:10",
        durationText: "3:22",
        onScrubChanged: { _ in },
        onScrubEnded: {}
    )
    .padding()
}
