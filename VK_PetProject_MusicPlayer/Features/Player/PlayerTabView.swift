import SwiftUI

struct PlayerTabView: View {
    @StateObject private var viewModel: PlayerViewModel

    init(track: Track, playerService: any PlayerServiceProtocol) {
        _viewModel = StateObject(
            wrappedValue: PlayerViewModel(track: track, playerService: playerService)
        )
    }

    var body: some View {
        PlayerView(viewModel: viewModel)
    }
}

#Preview {
    PlayerTabView(track: Track.samples[0], playerService: PlayerServiceMock())
}
