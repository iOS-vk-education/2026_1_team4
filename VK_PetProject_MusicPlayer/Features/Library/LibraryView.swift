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
    @State private var searching = false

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
                    PresetLibraryView()
                        .navigationTitle("Библиотека")
                        .navigationBarTitleDisplayMode(.inline)
                } else {
                    TrackListView(
                        viewModel: viewModel,
                        player: player,
                        onPreviewTrack: onPreviewTrack,
                        favoritesOnly: viewModel.section == .favorites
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
        .fileImporter(isPresented: $importing, allowedContentTypes: [.mp3], allowsMultipleSelection: false) { result in
            Task { await viewModel.handleImportSelection(result) }
        }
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
