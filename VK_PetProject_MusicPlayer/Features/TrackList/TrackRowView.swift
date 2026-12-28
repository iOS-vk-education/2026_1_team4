//
//  TrackRowView.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 02.12.2026.
//

import SwiftUI
import UIKit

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
    let onTap: () -> Void
    let onFavorite: () -> Void
    /// Ложный для строки, которая сама рисует общий фон вместе с inline-плеером.
    var showsHighlight = true

    var body: some View {
        HStack(spacing: Constants.spacing) {
            Button(action: onTap) {
                TrackRowDetails(track: track).contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: onFavorite) {
                Image(systemName: track.isFavorite ? "heart.fill" : "heart")
                    .foregroundStyle(AppColors.accent)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(track.isFavorite ? Text("Убрать из избранного") : Text("Добавить в избранное"))
            .accessibilityValue(Text(track.title))
        }
        .padding(.horizontal, Constants.horizontalPadding)
        .padding(.vertical, Constants.verticalPadding)
        .background {
            RoundedRectangle(cornerRadius: Constants.highlightRadius)
                .fill(AppColors.accent.opacity(showsHighlight && isSelected ? Constants.highlightOpacity : 0))
        }
    }

}

struct TrackRowDetails: View {
    let track: Track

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
    }

    private var artwork: some View {
        Group {
            switch track.artwork {
            case .remote(let url):
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .empty:
                        placeholderView
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                    case .failure:
                        placeholderView
                    @unknown default:
                        placeholderView
                    }
                }

            case .local(let url):
                if let image = UIImage(contentsOfFile: url.path) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    placeholderView
                }

            case .asset(let name):
                Image(name)
                    .resizable()
                    .scaledToFill()

            case .placeholder:
                placeholderView
            }
        }
        .frame(width: Constants.artworkSize, height: Constants.artworkSize)
        .clipShape(RoundedRectangle(cornerRadius: Constants.artworkRadius))
    }

    private var placeholderView: some View {
        ZStack {
            track.artworkColor
            Image(systemName: Constants.artworkIcon)
                .font(.system(size: Constants.artworkIconSize))
                .foregroundStyle(.white.opacity(0.9))
        }
    }
}

#Preview {
    List {
        TrackRowView(track: Track.samples[0], isSelected: true, onTap: {}, onFavorite: {})
        TrackRowView(track: Track.samples[1], isSelected: false, onTap: {}, onFavorite: {})
    }
}
