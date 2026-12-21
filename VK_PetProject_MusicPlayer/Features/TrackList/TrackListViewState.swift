//
//  TrackListViewState.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 02.12.2026.
//

import Foundation

enum TrackListViewState: Equatable, Sendable {
    case loading
    case empty
    case error(String)
    case content([Track])

    var favorites: [Track] {
        guard case .content(let tracks) = self else { return [] }
        return tracks.filter(\.isFavorite)
    }
}
