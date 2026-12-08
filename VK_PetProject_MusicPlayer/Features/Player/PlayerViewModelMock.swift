//
//  PlayerViewModelMock.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 04.12.2026.
//

import Foundation
import Combine
import SwiftUI

@MainActor
final class PlayerViewModelMock: PlayerViewModelProtocol {
    private enum Constants {
        static let title = "Blinding Lights"
        static let artist = "The Weeknd"
        static let artworkColor = Color.red
        static let progress = 0.35
        static let currentTimeText = "1:10"
        static let durationText = "3:22"
    }

    @Published private(set) var isPlaying: Bool
    @Published private(set) var progress: Double

    let title: String
    let artist: String
    let artworkColor: Color

    var currentTimeText: String { currentTimeTextValue }
    var durationText: String { durationTextValue }

    private let currentTimeTextValue: String
    private let durationTextValue: String

    init(
        title: String = Constants.title,
        artist: String = Constants.artist,
        artworkColor: Color = Constants.artworkColor,
        isPlaying: Bool = true,
        progress: Double = Constants.progress,
        currentTimeText: String = Constants.currentTimeText,
        durationText: String = Constants.durationText
    ) {
        self.title = title
        self.artist = artist
        self.artworkColor = artworkColor
        self.isPlaying = isPlaying
        self.progress = progress
        self.currentTimeTextValue = currentTimeText
        self.durationTextValue = durationText
    }

    func onAppear() {}

    func playPauseTapped() {
        isPlaying.toggle()
    }

    func backwardTapped() {}

    func forwardTapped() {}

    func scrubChanged(_ progress: Double) {
        self.progress = min(max(0, progress), 1)
    }

    func scrubEnded() {}
}
