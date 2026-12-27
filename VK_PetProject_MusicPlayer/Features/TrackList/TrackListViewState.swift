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

extension Array where Element == Track {
    func matching(_ query: String) -> [Track] {
        let terms = query.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !terms.isEmpty else { return self }
        return filter { track in
            terms.allSatisfy { track.title.localizedStandardContains($0) || track.artist.localizedStandardContains($0) }
        }
    }
}
