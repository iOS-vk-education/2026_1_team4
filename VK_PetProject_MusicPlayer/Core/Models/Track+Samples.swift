//
//  Track+Samples.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 02.12.2026.
//

import Foundation

private enum Constants {
    static let artworkName = "cover"
}

private let tracks = [
    Track(title: "Blinding Lights", artist: "The Weeknd", duration: 202, artworkColor: "red", artworkName: Constants.artworkName),
    Track(title: "Save Your Tears", artist: "The Weeknd", duration: 215, artworkColor: "blue", artworkName: Constants.artworkName),
    Track(title: "Levitating", artist: "Dua Lipa", duration: 203, artworkColor: "purple", artworkName: Constants.artworkName),
    Track(title: "Peaches", artist: "Justin Bieber", duration: 198, artworkColor: "orange", artworkName: Constants.artworkName),
    Track(title: "Kiss Me More", artist: "Doja Cat", duration: 208, artworkColor: "pink", artworkName: Constants.artworkName),
]

extension Track {
    static var samples: [Track] {
        tracks
    }
}
