//
//  MemoryDetailViewModelMock.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation
import PhotosUI
import SwiftUI
import Combine

@MainActor
final class MemoryDetailViewModelMock: MemoryDetailViewModelProtocol {
    @Published var memory: Memory?
    @Published var errorMessage: String?

    var storageRootURL: URL = FileManager.default.temporaryDirectory

    private(set) var loadCallCount = 0

    init(memory: Memory? = nil) {
        self.memory = memory
    }

    func load() async {
        loadCallCount += 1
    }

    func handleMediaSelection(_ items: [PhotosPickerItem]) async {}

    func importMedia(_ loaded: [LoadedMediaItem]) async {}

    func removeMedia(_ item: MemoryMediaItem) async {
        memory?.photos.removeAll { $0.id == item.id }
        memory?.videos.removeAll { $0.id == item.id }
    }

    func movePhoto(from source: IndexSet, to destination: Int) async {
        memory?.photos.move(fromOffsets: source, toOffset: destination)
    }

    func moveVideo(from source: IndexSet, to destination: Int) async {
        memory?.videos.move(fromOffsets: source, toOffset: destination)
    }

    func dismissError() {
        errorMessage = nil
    }

    // MARK: - Музыка

    @Published var localTracks: [Track] = []
    @Published var itunesResults: [RemoteTrack] = []
    @Published var isSearchingITunes = false
    @Published var playingPreviewURL: URL?

    func loadLocalTracks() async {}

    func importAudioFiles(urls: [URL]) async {}

    func fileURL(for track: Track) -> URL? {
        nil
    }

    func selectLocalTrack(_ track: Track) async {
        memory?.music = .local(trackID: track.id)
    }

    func itunesSearchTermChanged(_ term: String) {}

    func selectITunesTrack(_ remote: RemoteTrack) async {
        memory?.music = .remote(
            trackID: remote.id,
            title: remote.title,
            artistName: remote.artistName,
            artworkURL: remote.artworkURL?.absoluteString,
            pageURL: remote.pageURL?.absoluteString,
            audioFileRelativePath: nil
        )
    }

    func removeMusic() async {
        memory?.music = nil
    }

    func togglePreviewPlayback(url: URL) async {
        playingPreviewURL = playingPreviewURL == url ? nil : url
    }
}
