//
//  PulseApp.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 02.12.2026.
//

import SwiftUI
import Combine
import Foundation

@main
struct PulseApp: App {
    private let libraryService = TrackLibraryService(
        rootURL: FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("TrackLibrary", isDirectory: true)
    )
    private let playerService: any PlayerServiceProtocol = PlayerServiceMock()

    var body: some Scene {
        WindowGroup {
            TrackListView(
                viewModel: TrackListViewModel(libraryService: libraryService),
                playerService: playerService
            )
        }
    }
}
