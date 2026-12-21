import Foundation
import Observation

@MainActor
@Observable
final class LibraryITunesSearchViewModel {
    enum State: Equatable {
        case idle, loading, empty
        case results([RemoteTrack])
        case error(String)
    }

    private(set) var state: State = .idle
    private(set) var addingID: Int?
    var importError: String?
    private let search: ITunesSongSearch
    private let downloader: any MusicPreviewDownloading
    private let library: any TrackLibraryServiceProtocol

    init(
        network: any NetworkServiceProtocol,
        downloader: any MusicPreviewDownloading,
        library: any TrackLibraryServiceProtocol,
        delay: Duration = .milliseconds(350)
    ) {
        search = ITunesSongSearch(network: network, delay: delay)
        self.downloader = downloader
        self.library = library
    }

    func load(_ term: String) async {
        guard !Task.isCancelled else { return }
        guard !term.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            state = .idle
            return
        }
        state = .loading
        do {
            let results = try await search.results(for: term)
            guard !Task.isCancelled else { return }
            state = results.isEmpty ? .empty : .results(results)
        } catch {
            guard !Task.isCancelled else { return }
            state = .error(error.localizedDescription)
        }
    }

    func add(_ song: RemoteTrack) async -> Bool {
        guard let source = song.previewURL, addingID == nil, !Task.isCancelled else { return false }
        addingID = song.id
        importError = nil
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).m4a")
        defer {
            addingID = nil
            try? FileManager.default.removeItem(at: file)
        }
        do {
            let tracks = try await library.fetch()
            try Task.checkCancellation()
            if tracks.contains(where: { $0.title == song.title && $0.artist == song.artistName }) {
                importError = String(localized: "Этот трек уже есть в библиотеке.")
                return false
            }
            try await downloader.download(from: source, to: file)
            try Task.checkCancellation()
            try await library.addTrack(song.previewTrack, fileURL: file)
            return true
        } catch {
            if !Task.isCancelled { importError = error.localizedDescription }
            return false
        }
    }
}

extension RemoteTrack {
    var previewTrack: Track {
        Track(
            title: title,
            artist: artistName,
            duration: duration > 0 ? min(duration, 30) : 30,
            artworkColor: AppColors.artworkPlaceholder,
            artworkURL: artworkURL
        )
    }
}
