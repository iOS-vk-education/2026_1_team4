import SwiftUI

private enum Constants {
    static let title = "Избранное"
    static let emptyTitle = "Пока пусто"
    static let emptySubtitle = "Здесь появятся любимые треки"
    static let emptyIcon = "heart"
    static let emptyIconSize: CGFloat = 44
    static let spacing: CGFloat = 12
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
                emptyView
            }
        }
        .background(AppColors.background.ignoresSafeArea())
        .navigationTitle(Constants.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var emptyView: some View {
        VStack(spacing: Constants.spacing) {
            Image(systemName: Constants.emptyIcon)
                .resizable()
                .scaledToFit()
                .frame(
                    width: Constants.emptyIconSize,
                    height: Constants.emptyIconSize
                )
                .foregroundStyle(AppColors.textSecondary)

            Text(Constants.emptyTitle)
                .font(AppFonts.title)
                .foregroundStyle(AppColors.textPrimary)

            Text(Constants.emptySubtitle)
                .font(AppFonts.caption)
                .foregroundStyle(AppColors.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
