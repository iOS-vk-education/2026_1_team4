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

    private let memoryArchiveService = MemoryArchiveService(
        rootURL: FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PulseMemories", isDirectory: true)
    )

    private let mediaLoader = PhotosMediaLoader()

    private let itunesNetwork = NetworkService()

    private let musicPreviewDownloader = URLSessionMusicPreviewDownloader()

    var body: some Scene {
        WindowGroup {
            MainTabView(
                libraryService: libraryService,
                memoryArchiveService: memoryArchiveService,
                mediaLoader: mediaLoader,
                itunesNetwork: itunesNetwork,
                audioDownloader: musicPreviewDownloader
            )
        }
    }
}
