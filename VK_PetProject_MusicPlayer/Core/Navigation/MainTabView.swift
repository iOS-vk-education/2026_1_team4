import SwiftUI
import Combine

private enum Constants {
    static let emptyPlayerIcon = "music.note"
    static let emptyPlayerTitle = "Ничего не играет"
    static let emptyPlayerSubtitle = "Выберите трек в библиотеке"
    static let playerTabTitle = "Плеер"
    static let miniPlayerAnimationDuration: Double = 0.25
}

struct MainTabView<LibraryService: TrackLibraryServiceProtocol, PlayerService: PlayerServiceProtocol>: View {
    @State private var selectedTab: AppTab = .library
    @State private var playbackState: PlaybackState?
    @StateObject private var trackListViewModel: TrackListViewModel<LibraryService>
    @StateObject private var memoryArchiveViewModel: MemoryArchiveViewModel

    private let libraryService: LibraryService
    private let playerService: PlayerService
    private let memoryArchiveService: MemoryArchiveServiceProtocol
    private let mediaLoader: MediaLoading
    private let itunesNetwork: any NetworkServiceProtocol
    private let audioDownloader: any MusicPreviewDownloading

    init(
        libraryService: LibraryService,
        playerService: PlayerService,
        memoryArchiveService: MemoryArchiveServiceProtocol,
        mediaLoader: MediaLoading,
        itunesNetwork: any NetworkServiceProtocol,
        audioDownloader: any MusicPreviewDownloading
    ) {
        self.libraryService = libraryService
        self.playerService = playerService
        self.memoryArchiveService = memoryArchiveService
        self.mediaLoader = mediaLoader
        self.itunesNetwork = itunesNetwork
        self.audioDownloader = audioDownloader
        _trackListViewModel = StateObject(
            wrappedValue: TrackListViewModel(libraryService: libraryService)
        )
        _memoryArchiveViewModel = StateObject(
            wrappedValue: MemoryArchiveViewModel(archiveService: memoryArchiveService)
        )
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                tabView(for: tab)
                    .safeAreaInset(edge: .bottom) {
                        miniPlayer(for: tab)
                    }
                    .animation(
                        .easeInOut(duration: Constants.miniPlayerAnimationDuration),
                        value: playbackState == nil
                    )
                    .tabItem {
                        Label(tab.title, systemImage: tab.systemIconName)
                    }
                    .tag(tab)
            }
        }
        .tint(AppColors.accent)
        .onReceive(playerService.statePublisher) { state in
            playbackState = state
        }
    }

    // MARK: - Вкладки

    @ViewBuilder
    private func tabView(for tab: AppTab) -> some View {
        switch tab {
        case .player:
            if let track = playbackState?.track {
                PlayerTabView(track: track, playerService: playerService)
                    .id(track.id)
            } else {
                emptyPlayer
            }
        case .library:
            TrackListView(viewModel: trackListViewModel, onPlayTrack: play)
        case .favorites:
            NavigationStack {
                // TODO: Подключить реальную выдачу избранных треков из сервиса
                FavoritesView(tracks: [], onPlayTrack: play)
            }
            .tint(AppColors.accent)
        case .memories:
            MemoryArchiveView(
                viewModel: memoryArchiveViewModel,
                archiveService: memoryArchiveService,
                mediaLoader: mediaLoader,
                trackLibrary: libraryService,
                network: itunesNetwork,
                audioDownloader: audioDownloader
            )
        }
    }

    private var emptyPlayer: some View {
        NavigationStack {
            EmptyStateView(
                icon: Constants.emptyPlayerIcon,
                title: Constants.emptyPlayerTitle,
                subtitle: Constants.emptyPlayerSubtitle
            )
            .background(AppColors.background.ignoresSafeArea())
            .navigationTitle(Constants.playerTabTitle)
            .navigationBarTitleDisplayMode(.inline)
        }
        .tint(AppColors.accent)
    }

    // MARK: - Мини-плеер

    @ViewBuilder
    private func miniPlayer(for tab: AppTab) -> some View {
        if tab.showsMiniPlayer, let state = playbackState {
            MiniPlayerView(
                state: state,
                onTap: { selectedTab = .player },
                onPlayPause: togglePlayback
            )
        }
    }

    // MARK: - Управление воспроизведением

    private func play(_ track: Track) {
        if playerService.state?.track.id != track.id {
            playerService.load(track: track)
        }
        playerService.play()
        selectedTab = .player
    }

    private func togglePlayback() {
        guard let state = playerService.state else { return }
        if state.isPlaying {
            playerService.pause()
        } else {
            playerService.play()
        }
    }
}

#Preview {
    MainTabView(
        libraryService: TrackLibraryServiceMock(),
        playerService: PlayerServiceMock(),
        memoryArchiveService: MemoryArchiveServiceMock(),
        mediaLoader: PhotosMediaLoaderMock(),
        itunesNetwork: NetworkServiceMock(),
        audioDownloader: MusicPreviewDownloaderMock()
    )
}
