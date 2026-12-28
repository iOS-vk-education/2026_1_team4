import Foundation
import Observation

/// Ключ трека для сопоставления результатов iTunes с локальной библиотекой.
private struct TrackIdentity: Hashable {
    let title: String
    let artist: String
}

@MainActor
@Observable
final class LibraryITunesSearchViewModel {
    enum State: Equatable {
        case idle, loading, empty
        case results([RemoteTrack])
        case error(String)
    }

    /// Что показывать в правой части строки результата.
    enum RowState: Equatable {
        case adding
        case inLibrary
        case available
        case noPreview
    }

    private(set) var state: State = .idle
    private(set) var addingID: Int?
    var importError: String?
    /// Треки, добавленные из iTunes: сравниваем по точному идентификатору.
    private var libraryRemoteTrackIDs: Set<Int> = []
    /// Локальные и старые записи без iTunes ID: для них остаётся fallback по названию и исполнителю.
    private var localLibraryKeys: Set<TrackIdentity> = []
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
            if let tracks = try? await library.fetch(), !Task.isCancelled {
                remember(tracks)
            }
            guard !Task.isCancelled else { return }
            state = results.isEmpty ? .empty : .results(results)
        } catch {
            guard !Task.isCancelled else { return }
            state = .error(error.localizedDescription)
        }
    }

    /// Уже есть ли этот трек в библиотеке (с учётом локально импортированных).
    func isAlreadyAdded(_ song: RemoteTrack) -> Bool {
        if libraryRemoteTrackIDs.contains(song.id) { return true }
        return localLibraryKeys.contains(Self.identity(for: song))
    }

    /// Состояние строки: загрузка важнее бейджа, бейдж важнее наличия превью.
    func rowState(for song: RemoteTrack) -> RowState {
        if addingID == song.id { return .adding }
        if isAlreadyAdded(song) { return .inLibrary }
        return song.previewURL != nil ? .available : .noPreview
    }

    /// В поиске показываем только новые треки — то, чего ещё нет в библиотеке.
    var newSongs: [RemoteTrack] {
        guard case .results(let songs) = state else { return [] }
        return songs.filter { !isAlreadyAdded($0) }
    }

    /// Сколько результатов текущего поиска уже есть в библиотеке и скрыто из выдачи.
    var alreadyAddedCount: Int {
        guard case .results(let songs) = state else { return 0 }
        return songs.filter { isAlreadyAdded($0) }.count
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
            remember(tracks)
            if isAlreadyAdded(song) {
                importError = String(localized: "Этот трек уже есть в библиотеке.")
                return false
            }
            try await downloader.download(from: source, to: file)
            try Task.checkCancellation()
            try await library.addTrack(song.previewTrack, fileURL: file)
            libraryRemoteTrackIDs.insert(song.id)
            return true
        } catch {
            if !Task.isCancelled { importError = error.localizedDescription }
            return false
        }
    }

    private func remember(_ tracks: [Track]) {
        var remoteIDs: Set<Int> = []
        var localKeys: Set<TrackIdentity> = []
        for track in tracks {
            if let remoteTrackID = track.remoteTrackID {
                remoteIDs.insert(remoteTrackID)
            } else {
                localKeys.insert(Self.identity(for: track))
            }
        }
        libraryRemoteTrackIDs = remoteIDs
        localLibraryKeys = localKeys
    }

    private static func identity(for song: RemoteTrack) -> TrackIdentity {
        TrackIdentity(title: normalized(song.title), artist: normalized(song.artistName))
    }

    private static func identity(for track: Track) -> TrackIdentity {
        TrackIdentity(title: normalized(track.title), artist: normalized(track.artist))
    }

    /// Сравниваем без учёта регистра, диакритики и лишних пробелов,
    /// чтобы бейдж и проверка дубликата срабатывали одинаково.
    private static func normalized(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }
}

extension RemoteTrack {
    var previewTrack: Track {
        Track(
            title: title,
            artist: artistName,
            duration: duration > 0 ? min(duration, 30) : 30,
            artworkColor: AppColors.artworkPlaceholder,
            artworkURL: artworkURL,
            remoteTrackID: id
        )
    }
}
