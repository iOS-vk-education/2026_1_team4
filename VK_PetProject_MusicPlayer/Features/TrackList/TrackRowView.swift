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
    static let artworkRadius: CGFloat = 8
    static let artworkIcon = "music.note"
    static let artworkIconSize: CGFloat = 20
    static let spacing: CGFloat = 12
    static let textSpacing: CGFloat = 4
    static let horizontalPadding: CGFloat = 16
    static let verticalPadding: CGFloat = 8
    static let highlightRadius: CGFloat = 12
    static let highlightOpacity: Double = 0.18
}

struct TrackRowView: View {
    let track: Track
    let isSelected: Bool

    var body: some View {
        HStack(spacing: Constants.spacing) {
            artwork

            VStack(alignment: .leading, spacing: Constants.textSpacing) {
                Text(track.title)
                    .font(AppFonts.bodyEmphasized)
                    .foregroundStyle(AppColors.textPrimary)
                    .lineLimit(1)
                Text(track.artist)
                    .font(AppFonts.caption)
                    .foregroundStyle(AppColors.textSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: Constants.spacing)

            Text(track.duration.formattedTimecode())
                .font(AppFonts.timecode)
                .foregroundStyle(AppColors.textSecondary)
        }
        .padding(.horizontal, Constants.horizontalPadding)
        .padding(.vertical, Constants.verticalPadding)
        .background {
            RoundedRectangle(cornerRadius: Constants.highlightRadius)
                .fill(AppColors.accent.opacity(isSelected ? Constants.highlightOpacity : 0))
        }
        .contentShape(Rectangle())
    }

    private var artwork: some View {
        RoundedRectangle(cornerRadius: Constants.artworkRadius)
            .fill(AppColors.artworkPlaceholder)
            .frame(width: Constants.artworkSize, height: Constants.artworkSize)
            .overlay {
                if let artworkName = track.artworkName {
                    Image(artworkName)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: Constants.artworkIcon)
                        .font(.system(size: Constants.artworkIconSize))
                        .foregroundStyle(AppColors.textSecondary)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Constants.artworkRadius))
    }
}

#Preview {
    List {
        TrackRowView(track: Track.samples[0], isSelected: true)
        TrackRowView(track: Track.samples[1], isSelected: false)
    }
}
