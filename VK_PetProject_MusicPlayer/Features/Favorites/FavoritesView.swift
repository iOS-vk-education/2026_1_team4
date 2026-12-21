import SwiftUI

struct FavoritesView<Content: View>: View {
    let tracks: [Track]
    let list: ([Track]) -> Content

    var body: some View {
        if tracks.isEmpty {
            EmptyStateView(
                icon: "heart",
                title: "Пока пусто",
                subtitle: "Здесь появятся любимые треки"
            )
        } else {
            list(tracks)
        }
    }
}
