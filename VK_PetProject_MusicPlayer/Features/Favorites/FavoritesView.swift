import SwiftUI

private enum Constants {
    static let title = "Избранное"
    static let emptyTitle = "Пока пусто"
    static let emptySubtitle = "Здесь появятся любимые треки"
    static let emptyIcon = "heart"
}

struct FavoritesView: View {
    private let tracks: [Track]

    init(tracks: [Track]) {
        self.tracks = tracks
    }

    var body: some View {
        List(tracks) { track in
            TrackRowView(track: track, isSelected: false)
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
}

#Preview("Избранное") {
    NavigationStack {
        FavoritesView(tracks: Array(Track.samples))
    }
}

#Preview("Пустое избранное") {
    NavigationStack {
        FavoritesView(tracks: [])
    }
}
