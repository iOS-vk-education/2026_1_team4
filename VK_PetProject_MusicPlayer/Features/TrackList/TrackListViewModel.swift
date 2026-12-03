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

    func didSelectTrack(_ track: Track) {
        selectedTrack = track
    }

    func clearSelection() {
        selectedTrack = nil
    }
}
