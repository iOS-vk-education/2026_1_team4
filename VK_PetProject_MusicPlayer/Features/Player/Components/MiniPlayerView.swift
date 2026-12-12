import SwiftUI

private enum Constants {
    static let artworkSize: CGFloat = 40
    static let artworkRadius: CGFloat = 8
    static let artworkIcon = "music.note"
    static let artworkIconSize: CGFloat = 16
    static let spacing: CGFloat = 12
    static let textSpacing: CGFloat = 2
    static let horizontalPadding: CGFloat = 16
    static let verticalPadding: CGFloat = 8
    static let controlIconSize: CGFloat = 24
    static let playIcon = "play.fill"
    static let pauseIcon = "pause.fill"
    static let playLabel = "Воспроизвести"
    static let pauseLabel = "Пауза"
    static let openPlayerLabel = "Открыть плеер"
    static let separatorHeight: CGFloat = 0.5
}

struct MiniPlayerView: View {
    let state: PlaybackState
    let onTap: () -> Void
    let onPlayPause: () -> Void

    var body: some View {
        HStack(spacing: Constants.spacing) {
            Button(action: onTap) {
                HStack(spacing: Constants.spacing) {
                    artwork
                    trackInfo
                    Spacer(minLength: Constants.spacing)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Constants.openPlayerLabel)

            Button(action: onPlayPause) {
                Image(systemName: state.isPlaying ? Constants.pauseIcon : Constants.playIcon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: Constants.controlIconSize, height: Constants.controlIconSize)
                    .foregroundStyle(AppColors.textPrimary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(state.isPlaying ? Constants.pauseLabel : Constants.playLabel)
        }
        .padding(.horizontal, Constants.horizontalPadding)
        .padding(.vertical, Constants.verticalPadding)
        .background(AppColors.surface)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(AppColors.separator)
                .frame(height: Constants.separatorHeight)
        }
    }

    private var artwork: some View {
        ZStack {
            state.track.artworkColor
            Image(systemName: Constants.artworkIcon)
                .font(.system(size: Constants.artworkIconSize))
                .foregroundStyle(.white.opacity(0.9))
        }
        .frame(width: Constants.artworkSize, height: Constants.artworkSize)
        .clipShape(RoundedRectangle(cornerRadius: Constants.artworkRadius))
    }

    private var trackInfo: some View {
        VStack(alignment: .leading, spacing: Constants.textSpacing) {
            Text(state.track.title)
                .font(AppFonts.bodyEmphasized)
                .foregroundStyle(AppColors.textPrimary)
                .lineLimit(1)
            Text(state.track.artist)
                .font(AppFonts.caption)
                .foregroundStyle(AppColors.textSecondary)
                .lineLimit(1)
        }
    }
}

#Preview("Мини-плеер") {
    VStack {
        Spacer()
        MiniPlayerView(
            state: PlaybackState(
                track: Track.samples[0],
                isPlaying: true,
                currentTime: 30,
                duration: Track.samples[0].duration
            ),
            onTap: {},
            onPlayPause: {}
        )
    }
    .background(AppColors.background)
}
