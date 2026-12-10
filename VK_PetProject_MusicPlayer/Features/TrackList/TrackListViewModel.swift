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

    private let libraryService: Service

    init(libraryService: Service) {
        self.libraryService = libraryService
    }

    func loadTracks() async {
        state = .loading
        let result = await libraryService.fetch()
        switch result {
        case .success(let tracks):
            if tracks.isEmpty {
                state = .empty
            } else {
                state = .content(tracks)
            }
        case .failure(let error):
            state = .error(error.localizedDescription)
        }
    }

    func addDemoTrack() async {
        guard let url = Bundle.main.url(forResource: "music", withExtension: "mp3") else {
            state = .error("Файл music.mp3 не найден в бандле приложения.")
            return
        }
        let result = await libraryService.importTracks(from: [url])
        switch result {
        case .success:
            await loadTracks()
        case .failure(let error):
            state = .error(error.localizedDescription)
        }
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

        let result = await libraryService.delete(ids: ids)
        switch result {
        case .success:
            let remaining = tracks.filter { !ids.contains($0.id) }
            state = remaining.isEmpty ? .empty : .content(remaining)

            if let selectedTrack, ids.contains(selectedTrack.id) {
                self.selectedTrack = nil
            }
        case .failure(let error):
            state = .error(error.localizedDescription)
        }
    }
}
