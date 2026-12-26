//
//  TrackListViewModelMock.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 02.12.2026.
//

import Foundation
import Combine

@MainActor
final class TrackListViewModelMock: TrackListViewModelProtocol {
    @Published private(set) var state: TrackListViewState
    @Published private(set) var selectedTrack: Track? = nil
    @Published private(set) var isSelectionMode = false
    @Published private(set) var selectedTrackIDs: Set<Track.ID> = []
    @Published private(set) var importErrorMessage: String?

    init(state: TrackListViewState = .content(Track.samples)) {
        self.state = state
    }

    func loadTracks() async {}

    func handleImportSelection(_ result: Result<[URL], Error>) async {
        switch result {
        case .success(let urls):
            await importTracks(from: urls)
        case .failure(let error):
            let nsError = error as NSError
            let isCancelled = nsError.domain == NSCocoaErrorDomain && nsError.code == NSUserCancelledError
            guard !isCancelled else { return }
            importErrorMessage = error.localizedDescription
        }
    }

    func importTracks(from urls: [URL]) async {
        guard !urls.isEmpty, let sample = Track.samples.first else { return }
        let track = Track(
            title: sample.title,
            artist: sample.artist,
            duration: sample.duration,
            artworkColor: sample.artworkColor
        )
        if case .content(let tracks) = state {
            state = .content(tracks + [track])
        } else {
            state = .content([track])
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
        let remaining = tracks.filter { !ids.contains($0.id) }
        state = remaining.isEmpty ? .empty : .content(remaining)
        if let selectedTrack, !remaining.contains(selectedTrack) {
            self.selectedTrack = nil
        }
    }
}
