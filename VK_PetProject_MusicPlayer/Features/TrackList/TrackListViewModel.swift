//
//  TrackListViewModel.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 02.12.2026.
//

import Foundation
import Combine

@MainActor
final class TrackListViewModel<Service: TrackLibraryServiceProtocol>: ObservableObject, TrackListViewModelProtocol {
    @Published private(set) var state: TrackListViewState = .loading
    @Published private(set) var selectedTrack: Track? = nil
    @Published private(set) var isSelectionMode = false
    @Published private(set) var selectedTrackIDs: Set<Track.ID> = []
    @Published private(set) var importErrorMessage: String?

    @Published var section: LibrarySection = .tracks
    let libraryService: Service

    func refreshAfterImport() async {
        section = .tracks
        await loadTracks()
    }

    init(libraryService: Service) {
        self.libraryService = libraryService
    }

    func loadTracks() async {
        state = .loading
        do {
            let tracks = try await libraryService.fetch()
            state = tracks.isEmpty ? .empty : .content(tracks)
        } catch {
            state = .error(error.localizedDescription)
        }
    }

    func handleImportSelection(_ result: Result<[URL], Error>) async {
        switch result {
        case .success(let urls):
            await importTracks(from: urls)
        case .failure(let error):
            guard !isUserCancellation(error) else { return }
            importErrorMessage = error.localizedDescription
        }
    }

    func importTracks(from urls: [URL]) async {
        guard !urls.isEmpty else { return }
        do {
            _ = try await libraryService.importTracks(from: urls)
            await refreshAfterImport()
        } catch {
            importErrorMessage = error.localizedDescription
        }
    }

    func dismissImportError() {
        guard importErrorMessage != nil else { return }
        Task { @MainActor in
            importErrorMessage = nil
        }
    }

    func toggleFavorite(for track: Track) async {
        guard case .content(var tracks) = state,
              let index = tracks.firstIndex(where: { $0.id == track.id }) else { return }
        tracks[index].isFavorite.toggle()
        do {
            try await libraryService.setFavorite(id: track.id, isFavorite: tracks[index].isFavorite)
        } catch {
            state = .error(error.localizedDescription)
            return
        }
        state = .content(tracks)
        if selectedTrack?.id == track.id { selectedTrack = tracks[index] }
    }

    func didSelectTrack(_ track: Track) {
        selectedTrack = track
    }

    func clearSelection() {
        selectedTrack = nil
    }

    func toggleSelectionMode() {
        isSelectionMode.toggle()
        if !isSelectionMode {
            selectedTrackIDs.removeAll()
        }
    }

    func toggleSelection(for track: Track) {
        if selectedTrackIDs.contains(track.id) {
            selectedTrackIDs.remove(track.id)
        } else {
            selectedTrackIDs.insert(track.id)
        }
    }

    func selectForDeletion(_ track: Track) {
        selectedTrackIDs.insert(track.id)
    }

    func clearSelectedTracks() {
        selectedTrackIDs = []
    }

    func confirmDeletion() async {
        let ids = selectedTrackIDs
        selectedTrackIDs = []

        guard case .content(let tracks) = state, !ids.isEmpty else { return }

        do {
            try await libraryService.delete(ids: ids)
            let remaining = tracks.filter { !ids.contains($0.id) }
            state = remaining.isEmpty ? .empty : .content(remaining)

            if let selectedTrack, ids.contains(selectedTrack.id) {
                self.selectedTrack = nil
            }
        } catch {
            state = .error(error.localizedDescription)
        }
    }

    private func isUserCancellation(_ error: Error) -> Bool {
        let error = error as NSError
        return error.domain == NSCocoaErrorDomain && error.code == NSUserCancelledError
    }
}
