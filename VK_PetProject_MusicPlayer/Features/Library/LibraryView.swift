import SwiftUI
import UniformTypeIdentifiers

enum LibrarySection: Hashable {
    case tracks, favorites, presets
}

struct LibraryView<Service: TrackLibraryServiceProtocol>: View {
    @ObservedObject var viewModel: TrackListViewModel<Service>
    let player: AudioPreviewPlayer
    let network: any NetworkServiceProtocol
    let downloader: any MusicPreviewDownloading
    let onPreviewTrack: (Track) -> Void
    @State private var importing = false
    @State private var presetDestination: PresetDestination?
    @State private var searching = false
    @State private var metadataTrack: Track?
    @State private var restoreTrack: Track?
    @State private var restoreError = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Раздел библиотеки", selection: $viewModel.section) {
                    Text("Треки").tag(LibrarySection.tracks)
                    Text("Избранное").tag(LibrarySection.favorites)
                    Text("Пресеты").tag(LibrarySection.presets)
                }
                .pickerStyle(.segmented)
                .padding()
                .disabled(viewModel.isSelectionMode)

                if viewModel.section == .presets {
                    PresetLibraryView(tracks: viewModel.libraryService, destination: $presetDestination)
                        .navigationTitle("Библиотека")
                        .navigationBarTitleDisplayMode(.inline)
                } else {
                    TrackListView(
                        viewModel: viewModel,
                        player: player,
                        onPreviewTrack: onPreviewTrack,
                        favoritesOnly: viewModel.section == .favorites,
                        onFindMetadata: { metadataTrack = $0 },
                        onRestoreMetadata: { restoreTrack = $0 }
                    )
                }
            }
            .toolbar {
                if !viewModel.isSelectionMode && viewModel.section != .presets {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button("Добавить MP3", systemImage: "doc") { importing = true }
                            Button("Найти в iTunes", systemImage: "magnifyingglass") { searching = true }
                        } label: {
                            Label("Добавить музыку", systemImage: "plus")
                        }
                        .disabled(viewModel.state == .loading)
                    }
                }
            }
            .task { await viewModel.loadTracks() }
        }
        .toolbarVisibility(presetDestination == nil ? .visible : .hidden, for: .tabBar)
        .animation(.easeInOut(duration: 0.25), value: presetDestination == nil)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.mp3], allowsMultipleSelection: false) { result in
            Task { await viewModel.handleImportSelection(result) }
        }
        .sheet(item: $metadataTrack) { track in
            TrackMetadataSheet(track: track, network: network) { song in
                try await viewModel.libraryService.setMetadata(id: track.id, song: song)
                await viewModel.loadTracks()
            }
        }
        .alert("Восстановить исходные данные?", isPresented: Binding(
            get: { restoreTrack != nil }, set: { if !$0 { restoreTrack = nil } }
        ), presenting: restoreTrack) { track in
            Button("Восстановить") {
                Task {
                    do {
                        try await viewModel.libraryService.setMetadata(id: track.id, song: nil)
                        await viewModel.loadTracks()
                    } catch { restoreError = true }
                }
            }
            Button("Отмена", role: .cancel) {}
        }
        .alert("Не удалось восстановить данные", isPresented: $restoreError) { Button("OK") {} }
        .sheet(isPresented: $searching) {
            LibraryITunesSearchView(
                model: LibraryITunesSearchViewModel(
                    network: network,
                    downloader: downloader,
                    library: viewModel.libraryService
                ),
                onAdded: viewModel.refreshAfterImport
            )
        }
    }
}
