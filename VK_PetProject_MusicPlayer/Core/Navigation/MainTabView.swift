import SwiftUI
import Combine

struct MainTabView<LibraryService: TrackLibraryServiceProtocol>: View {
    @State private var selectedTab: AppTab = .memories
    @State private var previewPlayer = AudioPreviewPlayer()
    @StateObject private var trackListViewModel: TrackListViewModel<LibraryService>
    @StateObject private var memoryArchiveViewModel: MemoryArchiveViewModel

    private let libraryService: LibraryService
    private let memoryArchiveService: MemoryArchiveServiceProtocol
    private let mediaLoader: MediaLoading
    private let itunesNetwork: any NetworkServiceProtocol
    private let audioDownloader: any MusicPreviewDownloading

    init(
        libraryService: LibraryService,
        memoryArchiveService: MemoryArchiveServiceProtocol,
        mediaLoader: MediaLoading,
        itunesNetwork: any NetworkServiceProtocol,
        audioDownloader: any MusicPreviewDownloading
    ) {
        self.libraryService = libraryService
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
                    .tabItem {
                        Label(tab.title, systemImage: tab.systemIconName)
                    }
                    .tag(tab)
            }
        }
        .tint(AppColors.accent)
    }

    // MARK: - Вкладки

    @ViewBuilder
    private func tabView(for tab: AppTab) -> some View {
        switch tab {
        case .library:
            LibraryView(
                viewModel: trackListViewModel,
                player: previewPlayer,
                network: itunesNetwork,
                downloader: audioDownloader,
                onPreviewTrack: preview
            )
            .onDisappear { previewPlayer.stop() }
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

    private func preview(_ track: Track) {
        guard let url = libraryService.fileURL(for: track.id) else {
            previewPlayer.stop()
            return
        }
        Task {
            await previewPlayer.togglePreview(trackID: track.id, url: url)
        }
    }
}

#Preview {
    MainTabView(
        libraryService: TrackLibraryServiceMock(),
        memoryArchiveService: MemoryArchiveServiceMock(),
        mediaLoader: PhotosMediaLoaderMock(),
        itunesNetwork: NetworkServiceMock(),
        audioDownloader: MusicPreviewDownloaderMock()
    )
}
