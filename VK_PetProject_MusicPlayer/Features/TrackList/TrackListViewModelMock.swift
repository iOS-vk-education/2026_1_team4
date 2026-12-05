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

    init(state: TrackListViewState = .content(Track.samples)) {
        self.state = state
    }

    func loadTracks() async {}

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

    func confirmDeletion() {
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
