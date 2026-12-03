//
//  TrackListViewModelProtocol.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 02.12.2026.
//

import Foundation
import Combine

@MainActor
protocol TrackListViewModelProtocol: ObservableObject, AnyObject {
    var state: TrackListViewState { get }
    var selectedTrack: Track? { get }

    func loadTracks() async
    func didSelectTrack(_ track: Track)
    func clearSelection()
}
