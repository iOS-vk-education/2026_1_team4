import SwiftUI

private enum Constants {
    static let title = "Избранное"
    static let emptyTitle = "Пока пусто"
    static let emptySubtitle = "Здесь появятся любимые треки"
    static let emptyIcon = "heart"
}

struct FavoritesView: View {
    private let tracks: [Track]
    private let onPlayTrack: ((Track) -> Void)?

    init(tracks: [Track], onPlayTrack: ((Track) -> Void)? = nil) {
        self.tracks = tracks
        self.onPlayTrack = onPlayTrack
    }

    var body: some View {
        List(tracks) { track in
            row(for: track)
                .listRowBackground(AppColors.surface)
                .listRowSeparatorTint(AppColors.separator)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .overlay {
            if tracks.isEmpty {
                EmptyStateView(
                    icon: Constants.emptyIcon,
                    title: Constants.emptyTitle,
                    subtitle: Constants.emptySubtitle
                )
            }
        }
        .background(AppColors.background.ignoresSafeArea())
        .navigationTitle(Constants.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func row(for track: Track) -> some View {
        if let onPlayTrack {
            Button {
                onPlayTrack(track)
            } label: {
                TrackRowView(track: track, isSelected: false)
            }
            .buttonStyle(.plain)
        } else {
            TrackRowView(track: track, isSelected: false)
        }
    }
}

#Preview("Избранное") {
    NavigationStack {
        FavoritesView(tracks: Array(Track.samples), onPlayTrack: { _ in })
    }
}

#Preview("Пустое избранное") {
    NavigationStack {
        FavoritesView(tracks: [])
    }
}
