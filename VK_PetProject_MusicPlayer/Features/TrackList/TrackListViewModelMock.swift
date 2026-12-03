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
}
