//
//  TrackRowView.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 02.12.2026.
//

import SwiftUI
import Combine

private enum Constants {
    static let artworkSize: CGFloat = 48
    static let spacing: CGFloat = 12
}

struct TrackRowView: View {
    let track: Track
    let isSelected: Bool

    var body: some View {
        HStack(spacing: Constants.spacing) {
            RoundedRectangle(cornerRadius: 6)
                .fill(AppColors.artworkPlaceholder)
                .frame(width: Constants.artworkSize, height: Constants.artworkSize)

            VStack(alignment: .leading, spacing: 4) {
                Text(track.title)
                    .font(AppFonts.bodyEmphasized)
                    .foregroundStyle(isSelected ? AppColors.accent : AppColors.textPrimary)
                Text(track.artist)
                    .font(AppFonts.caption)
                    .foregroundStyle(AppColors.textSecondary)
            }

            Spacer()

            Text(track.duration.formattedTimecode())
                .font(AppFonts.timecode)
                .foregroundStyle(AppColors.textSecondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

}

#Preview {
    List {
        TrackRowView(track: Track.samples[0], isSelected: false)
        TrackRowView(track: Track.samples[1], isSelected: true)
    }
}
