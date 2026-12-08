//
//  PlayerViewModelProtocol.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 04.12.2026.
//

import Foundation
import Combine
import SwiftUI

@MainActor
protocol PlayerViewModelProtocol: ObservableObject {
    var title: String { get }
    var artist: String { get }
    var artworkColor: Color { get }
    var isPlaying: Bool { get }
    var progress: Double { get }
    var currentTimeText: String { get }
    var durationText: String { get }

    func onAppear()
    func playPauseTapped()
    func backwardTapped()
    func forwardTapped()
    func scrubChanged(_ progress: Double)
    func scrubEnded()
}
